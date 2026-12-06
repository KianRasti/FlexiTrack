-- ============================================================================
-- Migration 012: Free Acquisition Attribution (Google Play Install Referrer)
-- ============================================================================
-- Purpose
--   Record WHERE each user came from, for free, using nothing but Google-owned
--   infrastructure (Play Install Referrer) plus the Supabase project the app
--   already uses. No third-party attribution SDK (no AppsFlyer/Adjust/Branch).
--
-- Why a separate table instead of columns on `profiles`
--   Migration 011 revokes blanket UPDATE on public.profiles and re-grants only
--   (full_name, username, display_name, avatar_url, avatar_state,
--   equipped_icon_id) to `authenticated`. Writing an acquisition column from the
--   client would therefore fail. A dedicated table also lets us make first-touch
--   attribution APPEND-ONLY (no client UPDATE/DELETE) so it can never be
--   tampered with or lost.
--
-- Model
--   One row per user_id (anonymous user ids included). `install_id` is derived
--   from the Play referrer click/install timestamps so the same physical install
--   keeps one stable id even after the anonymous -> registered account migration
--   creates a new auth user id. Group by install_id for unique-install counts.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.acquisition_attribution (
  id                            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id                       uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,

  -- Stable per-install identity (Play-derived when available)
  install_id                    text NOT NULL,

  -- Parsed from the Play `referrer` query parameter
  source                        text,   -- utm_source  -> e.g. "creator_ahmet"
  medium                        text,   -- utm_medium  -> e.g. "tiktok"
  campaign                      text,   -- utm_campaign-> e.g. "phase2_micro"
  content                       text,   -- utm_content -> e.g. "reel_03"

  -- Forensics / audit
  raw_referrer                  text,   -- verbatim string Play returned
  is_organic                    boolean NOT NULL DEFAULT false,
  referrer_click_ts             bigint, -- seconds, server-side
  install_begin_ts              bigint, -- seconds, server-side

  -- Client context
  is_anonymous                  boolean,
  platform                      text,
  app_version                   text,

  created_at                    timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT acquisition_attribution_user_id_key UNIQUE (user_id)
);

COMMENT ON TABLE  public.acquisition_attribution IS
  'Free first-touch acquisition attribution sourced from the Google Play Install Referrer API. Append-only.';
COMMENT ON COLUMN public.acquisition_attribution.install_id IS
  'Stable per-install id: "<referrer_click_ts>-<install_begin_ts>" from Play, else a persisted random UUID. Group by this for unique install counts.';
COMMENT ON COLUMN public.acquisition_attribution.source IS
  'utm_source from the Play referrer param — the creator/campaign key, e.g. creator_ahmet.';

CREATE INDEX IF NOT EXISTS idx_acq_attr_source     ON public.acquisition_attribution (source);
CREATE INDEX IF NOT EXISTS idx_acq_attr_install    ON public.acquisition_attribution (install_id);
CREATE INDEX IF NOT EXISTS idx_acq_attr_created_at ON public.acquisition_attribution (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_acq_attr_campaign   ON public.acquisition_attribution (campaign);

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------
ALTER TABLE public.acquisition_attribution ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users insert own acquisition row" ON public.acquisition_attribution;
CREATE POLICY "Users insert own acquisition row"
  ON public.acquisition_attribution
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

-- The app may read its own row back.
DROP POLICY IF EXISTS "Users read own acquisition row" ON public.acquisition_attribution;
CREATE POLICY "Users read own acquisition row"
  ON public.acquisition_attribution
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- First-touch is immutable from the client: no UPDATE, no DELETE.
REVOKE UPDATE, DELETE ON public.acquisition_attribution FROM anon, authenticated;
GRANT  SELECT, INSERT ON public.acquisition_attribution TO authenticated;

-- ---------------------------------------------------------------------------
-- Admin reporting view: install -> registration -> paid conversion
-- ---------------------------------------------------------------------------
-- security_invoker = true so RLS still applies for normal clients; the Google
-- Apps Script dashboard reads this with the service_role key, which bypasses RLS.
CREATE OR REPLACE VIEW public.acquisition_funnel
WITH (security_invoker = true) AS
SELECT
  a.install_id,
  a.user_id,
  COALESCE(a.source, '(organic)')   AS source,
  a.medium,
  a.campaign,
  a.content,
  a.is_organic,
  a.is_anonymous,
  a.platform,
  a.app_version,
  a.created_at                      AS first_seen_at,
  COALESCE(p.is_pro, false)         AS is_pro,
  p.pro_started_date,
  p.pro_end_date,
  p.next_payment_due_date,
  (a.is_anonymous = false)          AS registered
FROM public.acquisition_attribution a
LEFT JOIN public.profiles p ON p.id = a.user_id;

COMMENT ON VIEW public.acquisition_funnel IS
  'Install -> registration -> paid status per acquisition source. Read with service_role for the dashboard.';

-- Admin/service contexts only — regular app clients use the table directly.
REVOKE ALL ON public.acquisition_funnel FROM anon, authenticated;
-- Explicit grant for the reporting role (the Apps Script dashboard reads this
-- with the service_role key and bypasses RLS).
GRANT SELECT ON public.acquisition_funnel TO service_role;
