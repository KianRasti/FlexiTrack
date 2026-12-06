-- ============================================================================
-- Migration 016: Affiliate Commission Ledger, Payouts & Referral Code RPC
-- ============================================================================
-- Purpose
--   Add an in-house affiliate ledger on top of `acquisition_attribution` and
--   the `revenuecat-webhook` Edge Function:
--     1. `affiliates`              - Approved creator/partner codes & terms
--     2. `affiliate_payouts`       - Monthly manual payouts
--     3. `affiliate_commissions`   - Append-only commission ledger (idempotent
--                                    on RevenueCat `event_id`)
--     4. `apply_referral_code`     - Authenticated RPC for in-app referral
--                                    code entry (respects first-touch & paid)
--     5. `affiliate_earnings_summary` - Service-role reporting view
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Affiliates table
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.affiliates (
  code                  text PRIMARY KEY,
  display_name          text NOT NULL,
  email                 text,
  platform              text,
  commission_rate       numeric(5,4) NOT NULL DEFAULT 0.3000
                        CHECK (commission_rate >= 0 AND commission_rate <= 1),
  commission_cap_months integer NOT NULL DEFAULT 12
                        CHECK (commission_cap_months > 0),
  hold_days             integer NOT NULL DEFAULT 14
                        CHECK (hold_days >= 0),
  status                text NOT NULL DEFAULT 'active'
                        CHECK (status IN ('active', 'paused', 'terminated')),
  payout_method         text,
  payout_details        jsonb NOT NULL DEFAULT '{}'::jsonb,
  notes                 text,
  created_at            timestamptz NOT NULL DEFAULT now(),
  updated_at            timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT affiliates_code_format_check
    CHECK (code = lower(trim(code)) AND length(code) >= 2)
);

COMMENT ON TABLE public.affiliates IS
  'Approved affiliate/creator partners. `code` matches `acquisition_attribution.source` and `creator_outreach.creator_key`.';

-- ---------------------------------------------------------------------------
-- 2. Affiliate payouts table (created before commissions for FK)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.affiliate_payouts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  affiliate_code  text NOT NULL REFERENCES public.affiliates(code) ON UPDATE CASCADE,
  amount_usd      numeric(10,2) NOT NULL CHECK (amount_usd > 0),
  payout_method   text,
  reference       text,
  status          text NOT NULL DEFAULT 'paid'
                  CHECK (status IN ('pending', 'paid', 'failed')),
  notes           text,
  paid_at         timestamptz NOT NULL DEFAULT now(),
  created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_affiliate_payouts_code_paid
  ON public.affiliate_payouts (affiliate_code, paid_at DESC);

-- ---------------------------------------------------------------------------
-- 3. Affiliate commissions ledger (append-only)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.affiliate_commissions (
  id                          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id                    text NOT NULL UNIQUE,
  affiliate_code              text NOT NULL REFERENCES public.affiliates(code) ON UPDATE CASCADE,
  user_id                     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  event_type                  text NOT NULL
                              CHECK (event_type IN (
                                'INITIAL_PURCHASE',
                                'RENEWAL',
                                'NON_RENEWING_PURCHASE',
                                'REFUND',
                                'ADJUSTMENT'
                              )),
  product_id                  text,
  store                       text,
  environment                 text NOT NULL DEFAULT 'PRODUCTION',
  transaction_id              text,
  original_transaction_id     text,
  gross_usd                   numeric(10,4) NOT NULL,
  takehome_percentage         numeric(5,4) NOT NULL DEFAULT 0.8500,
  tax_percentage              numeric(5,4) NOT NULL DEFAULT 0.0000,
  net_usd                     numeric(10,4) NOT NULL,
  commission_rate             numeric(5,4) NOT NULL,
  commission_usd              numeric(10,4) NOT NULL,
  currency                    text,
  price_in_purchased_currency numeric(10,4),
  purchased_at                timestamptz NOT NULL,
  available_at                timestamptz NOT NULL,
  status                      text NOT NULL DEFAULT 'pending'
                              CHECK (status IN ('pending', 'available', 'paid', 'void')),
  payout_id                   uuid REFERENCES public.affiliate_payouts(id) ON DELETE SET NULL,
  raw_event                   jsonb,
  created_at                  timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_aff_comm_code_created
  ON public.affiliate_commissions (affiliate_code, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_aff_comm_user_purchased
  ON public.affiliate_commissions (user_id, purchased_at);
CREATE INDEX IF NOT EXISTS idx_aff_comm_tx
  ON public.affiliate_commissions (transaction_id);
CREATE INDEX IF NOT EXISTS idx_aff_comm_orig_tx
  ON public.affiliate_commissions (original_transaction_id);
CREATE INDEX IF NOT EXISTS idx_aff_comm_status_avail
  ON public.affiliate_commissions (status, available_at);

-- ---------------------------------------------------------------------------
-- 4. Row Level Security & Privileges (service_role only)
-- ---------------------------------------------------------------------------
ALTER TABLE public.affiliates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.affiliate_payouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.affiliate_commissions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.affiliates FROM anon, authenticated;
REVOKE ALL ON public.affiliate_payouts FROM anon, authenticated;
REVOKE ALL ON public.affiliate_commissions FROM anon, authenticated;

GRANT ALL ON public.affiliates TO service_role;
GRANT ALL ON public.affiliate_payouts TO service_role;
GRANT ALL ON public.affiliate_commissions TO service_role;

-- ---------------------------------------------------------------------------
-- 5. RPC: apply_referral_code(p_code text)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.apply_referral_code(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid             uuid;
  v_code            text;
  v_aff_exists      boolean;
  v_is_pro          boolean;
  v_pro_started     timestamptz;
  v_existing_source text;
  v_existing_org    boolean;
  v_found_attr      boolean := false;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_authenticated');
  END IF;

  v_code := lower(trim(coalesce(p_code, '')));
  IF v_code = '' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_or_inactive_code');
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.affiliates
    WHERE code = v_code AND status = 'active'
  ) INTO v_aff_exists;

  IF NOT v_aff_exists THEN
    RETURN jsonb_build_object('ok', false, 'error', 'invalid_or_inactive_code');
  END IF;

  SELECT p.is_pro, p.pro_started_date
  INTO v_is_pro, v_pro_started
  FROM public.profiles p
  WHERE p.id = v_uid;

  IF coalesce(v_is_pro, false) = true OR v_pro_started IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'already_subscribed');
  END IF;

  SELECT a.source, a.is_organic, true
  INTO v_existing_source, v_existing_org, v_found_attr
  FROM public.acquisition_attribution a
  WHERE a.user_id = v_uid;

  IF v_found_attr THEN
    IF coalesce(v_existing_org, false) = false
       AND v_existing_source IS NOT NULL
       AND v_existing_source <> 'google-play' THEN
      RETURN jsonb_build_object(
        'ok', false,
        'error', 'already_attributed',
        'existing_source', v_existing_source
      );
    END IF;

    UPDATE public.acquisition_attribution
    SET source = v_code,
        medium = 'referral_code',
        is_organic = false
    WHERE user_id = v_uid;
  ELSE
    INSERT INTO public.acquisition_attribution (
      user_id,
      install_id,
      source,
      medium,
      is_organic,
      is_anonymous,
      platform
    ) VALUES (
      v_uid,
      'code-' || v_uid::text,
      v_code,
      'referral_code',
      false,
      false,
      'unknown'
    );
  END IF;

  RETURN jsonb_build_object('ok', true, 'affiliate_code', v_code);
END;
$$;

REVOKE ALL ON FUNCTION public.apply_referral_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.apply_referral_code(text) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 6. Reporting View: affiliate_earnings_summary (service_role only)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.affiliate_earnings_summary
WITH (security_invoker = true) AS
WITH attr_stats AS (
  SELECT
    a.source AS affiliate_code,
    count(DISTINCT a.install_id) AS unique_installs,
    count(DISTINCT a.user_id) FILTER (WHERE a.is_anonymous IS FALSE) AS registered_users
  FROM public.acquisition_attribution a
  WHERE a.source IS NOT NULL
    AND a.is_organic = false
  GROUP BY a.source
),
comm_stats AS (
  SELECT
    c.affiliate_code,
    count(DISTINCT c.user_id) FILTER (WHERE c.commission_usd > 0) AS paying_subscribers,
    coalesce(sum(c.gross_usd), 0)::numeric(12,4) AS total_gross_usd,
    coalesce(sum(c.net_usd), 0)::numeric(12,4) AS total_net_usd,
    coalesce(sum(c.commission_usd), 0)::numeric(12,4) AS total_earned_usd,
    coalesce(sum(c.commission_usd) FILTER (
      WHERE c.commission_usd > 0 AND c.available_at > now()
    ), 0)::numeric(12,4) AS pending_usd,
    coalesce(sum(c.commission_usd) FILTER (
      WHERE c.commission_usd < 0 OR c.available_at <= now()
    ), 0)::numeric(12,4) AS matured_usd
  FROM public.affiliate_commissions c
  WHERE c.status <> 'void'
  GROUP BY c.affiliate_code
),
payout_stats AS (
  SELECT
    p.affiliate_code,
    coalesce(sum(p.amount_usd), 0)::numeric(12,2) AS paid_out_usd
  FROM public.affiliate_payouts p
  WHERE p.status = 'paid'
  GROUP BY p.affiliate_code
)
SELECT
  aff.code,
  aff.display_name,
  aff.platform,
  aff.status,
  aff.commission_rate,
  aff.commission_cap_months,
  aff.hold_days,
  coalesce(at.unique_installs, 0) AS unique_installs,
  coalesce(at.registered_users, 0) AS registered_users,
  coalesce(cm.paying_subscribers, 0) AS paying_subscribers,
  coalesce(cm.total_gross_usd, 0)::numeric(12,4) AS total_gross_usd,
  coalesce(cm.total_net_usd, 0)::numeric(12,4) AS total_net_usd,
  coalesce(cm.total_earned_usd, 0)::numeric(12,4) AS total_earned_usd,
  coalesce(cm.pending_usd, 0)::numeric(12,4) AS pending_usd,
  coalesce(cm.matured_usd, 0)::numeric(12,4) AS matured_usd,
  coalesce(po.paid_out_usd, 0)::numeric(12,2) AS paid_out_usd,
  greatest(0, coalesce(cm.matured_usd, 0) - coalesce(po.paid_out_usd, 0))::numeric(12,4) AS payable_usd,
  ((coalesce(cm.matured_usd, 0) - coalesce(po.paid_out_usd, 0)) >= 20) AS meets_payout_threshold
FROM public.affiliates aff
LEFT JOIN attr_stats at ON at.affiliate_code = aff.code
LEFT JOIN comm_stats cm ON cm.affiliate_code = aff.code
LEFT JOIN payout_stats po ON po.affiliate_code = aff.code;

COMMENT ON VIEW public.affiliate_earnings_summary IS
  'Per-affiliate installs, conversions, earnings, hold/matured balances, and payout eligibility. Service-role only.';

REVOKE ALL ON public.affiliate_earnings_summary FROM anon, authenticated;
GRANT SELECT ON public.affiliate_earnings_summary TO service_role;
