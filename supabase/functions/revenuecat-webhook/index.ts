import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

type AffiliateResult = {
  recorded: boolean;
  reason?: string;
  event_id?: string;
  affiliate_code?: string;
  commission_usd?: number;
  error?: string;
};

function round4(value: number): number {
  return Math.round(value * 10000) / 10000;
}

function addUtcMonths(date: Date, months: number): Date {
  const result = new Date(date.getTime());
  result.setUTCMonth(result.getUTCMonth() + months);
  return result;
}

function summarizeEvent(event: any): Record<string, unknown> {
  return {
    id: event.id ?? null,
    type: event.type ?? null,
    app_user_id: event.app_user_id ?? null,
    environment: event.environment ?? null,
    period_type: event.period_type ?? null,
    product_id: event.product_id ?? null,
    store: event.store ?? null,
    price: event.price ?? null,
    currency: event.currency ?? null,
    price_in_purchased_currency: event.price_in_purchased_currency ?? null,
    takehome_percentage: event.takehome_percentage ?? null,
    tax_percentage: event.tax_percentage ?? null,
    cancel_reason: event.cancel_reason ?? null,
    transaction_id: event.transaction_id ?? null,
    original_transaction_id: event.original_transaction_id ?? null,
    purchased_at_ms: event.purchased_at_ms ?? null,
    expiration_at_ms: event.expiration_at_ms ?? null,
  };
}

async function recordAffiliateCommission(
  supabase: any,
  event: any,
): Promise<AffiliateResult> {
  const userId = event.app_user_id as string;
  const eventType = event.type as string;

  if (event.environment !== 'PRODUCTION') {
    return { recorded: false, reason: 'non_production' };
  }

  const isPaidEvent =
    eventType === 'INITIAL_PURCHASE' ||
    eventType === 'RENEWAL' ||
    eventType === 'NON_RENEWING_PURCHASE';

  const isRefundEvent =
    eventType === 'CANCELLATION' &&
    (event.cancel_reason === 'CUSTOMER_SUPPORT' ||
      (typeof event.price === 'number' && event.price < 0));

  if (!isPaidEvent && !isRefundEvent) {
    if (eventType === 'CANCELLATION') {
      return { recorded: false, reason: 'normal_cancellation' };
    }
    return { recorded: false, reason: 'ignored_event_type' };
  }

  if (
    isPaidEvent &&
    (event.period_type === 'TRIAL' ||
      typeof event.price !== 'number' ||
      event.price <= 0)
  ) {
    return { recorded: false, reason: 'trial_or_zero_price' };
  }

  const purchasedAtMs =
    typeof event.purchased_at_ms === 'number' ? event.purchased_at_ms : Date.now();
  const purchasedAtDate = new Date(purchasedAtMs);
  const purchasedAtIso = purchasedAtDate.toISOString();

  const eventId =
    typeof event.id === 'string' && event.id.trim().length > 0
      ? event.id.trim()
      : `${eventType}:${event.transaction_id ?? 'no_tx'}:${purchasedAtMs}`;

  // 1. Attribution lookup
  const { data: attr, error: attrErr } = await supabase
    .from('acquisition_attribution')
    .select('source, is_organic')
    .eq('user_id', userId)
    .maybeSingle();

  if (attrErr) throw attrErr;

  const rawSource = typeof attr?.source === 'string' ? attr.source.trim().toLowerCase() : '';
  if (!attr || attr.is_organic === true || !rawSource || rawSource === 'google-play') {
    return { recorded: false, reason: 'organic_or_unattributed' };
  }

  // 2. Affiliate lookup
  const { data: affiliate, error: affErr } = await supabase
    .from('affiliates')
    .select('code, status, commission_rate, commission_cap_months, hold_days')
    .eq('code', rawSource)
    .maybeSingle();

  if (affErr) throw affErr;

  if (!affiliate) {
    return { recorded: false, reason: 'unknown_affiliate', affiliate_code: rawSource };
  }

  // Allow renewals and refunds even if affiliate is paused/terminated; block new initial purchases
  if (
    (eventType === 'INITIAL_PURCHASE' || eventType === 'NON_RENEWING_PURCHASE') &&
    affiliate.status !== 'active'
  ) {
    return { recorded: false, reason: 'affiliate_inactive', affiliate_code: affiliate.code };
  }

  // 3. Handle Refund clawback
  if (isRefundEvent) {
    let origQuery = supabase
      .from('affiliate_commissions')
      .select('id, affiliate_code, product_id, store, transaction_id, original_transaction_id, gross_usd, takehome_percentage, tax_percentage, net_usd, commission_rate, commission_usd, currency, price_in_purchased_currency')
      .eq('user_id', userId)
      .gt('commission_usd', 0)
      .neq('status', 'void');

    if (typeof event.transaction_id === 'string' && event.transaction_id.length > 0) {
      origQuery = origQuery.eq('transaction_id', event.transaction_id);
    } else if (
      typeof event.original_transaction_id === 'string' &&
      event.original_transaction_id.length > 0
    ) {
      origQuery = origQuery.eq('original_transaction_id', event.original_transaction_id);
    }

    const { data: origList, error: origErr } = await origQuery
      .order('purchased_at', { ascending: false })
      .limit(1);

    if (origErr) throw origErr;

    const orig = origList?.[0];
    if (!orig) {
      return { recorded: false, reason: 'no_commission_to_refund', affiliate_code: affiliate.code };
    }

    // Prevent double-clawback on the same original commission
    const { data: existingRefund, error: dupRefErr } = await supabase
      .from('affiliate_commissions')
      .select('id')
      .eq('event_type', 'REFUND')
      .contains('raw_event', { reversed_commission_id: orig.id })
      .limit(1);

    if (dupRefErr) throw dupRefErr;
    if (existingRefund && existingRefund.length > 0) {
      return { recorded: false, reason: 'duplicate_refund', affiliate_code: affiliate.code };
    }

    const refundCommission = round4(-Number(orig.commission_usd));
    const nowIso = new Date().toISOString();

    const { error: insertRefErr } = await supabase.from('affiliate_commissions').insert({
      event_id: eventId,
      affiliate_code: orig.affiliate_code,
      user_id: userId,
      event_type: 'REFUND',
      product_id: event.product_id ?? orig.product_id,
      store: event.store ?? orig.store,
      environment: event.environment,
      transaction_id: event.transaction_id ?? orig.transaction_id,
      original_transaction_id: event.original_transaction_id ?? orig.original_transaction_id,
      gross_usd: round4(-Number(orig.gross_usd)),
      takehome_percentage: orig.takehome_percentage,
      tax_percentage: orig.tax_percentage,
      net_usd: round4(-Number(orig.net_usd)),
      commission_rate: orig.commission_rate,
      commission_usd: refundCommission,
      currency: event.currency ?? orig.currency,
      price_in_purchased_currency: orig.price_in_purchased_currency
        ? round4(-Number(orig.price_in_purchased_currency))
        : null,
      purchased_at: purchasedAtIso,
      available_at: nowIso,
      status: 'available',
      raw_event: {
        ...summarizeEvent(event),
        reversed_commission_id: orig.id,
      },
    });

    if (insertRefErr) {
      if (insertRefErr.code === '23505') {
        return { recorded: false, reason: 'duplicate_event', event_id: eventId };
      }
      throw insertRefErr;
    }

    return {
      recorded: true,
      event_id: eventId,
      affiliate_code: orig.affiliate_code,
      commission_usd: refundCommission,
    };
  }

  // 4. Enforce commission_cap_months on renewals
  if (eventType === 'RENEWAL') {
    const { data: firstRows, error: firstErr } = await supabase
      .from('affiliate_commissions')
      .select('purchased_at')
      .eq('affiliate_code', affiliate.code)
      .eq('user_id', userId)
      .in('event_type', ['INITIAL_PURCHASE', 'RENEWAL'])
      .gt('commission_usd', 0)
      .neq('status', 'void')
      .order('purchased_at', { ascending: true })
      .limit(1);

    if (firstErr) throw firstErr;

    const firstRow = firstRows?.[0];
    if (firstRow?.purchased_at) {
      const capMonths = Number(affiliate.commission_cap_months ?? 12);
      const cutoff = addUtcMonths(new Date(firstRow.purchased_at), capMonths);
      if (purchasedAtDate > cutoff) {
        return {
          recorded: false,
          reason: 'cap_exceeded',
          affiliate_code: affiliate.code,
        };
      }
    }
  }

  // 5. Calculate net & commission for paid event
  const grossUsd = round4(Number(event.price));
  const takehome =
    typeof event.takehome_percentage === 'number' ? event.takehome_percentage : 0.85;
  const tax = typeof event.tax_percentage === 'number' ? event.tax_percentage : 0.0;
  const netUsd = round4(grossUsd * takehome * (1 - tax));
  const rate = Number(affiliate.commission_rate);
  const commissionUsd = round4(netUsd * rate);
  const holdDays = Number(affiliate.hold_days ?? 14);
  const availableAtIso = new Date(purchasedAtMs + holdDays * 86400000).toISOString();

  const { error: insertErr } = await supabase.from('affiliate_commissions').insert({
    event_id: eventId,
    affiliate_code: affiliate.code,
    user_id: userId,
    event_type: eventType,
    product_id: event.product_id ?? null,
    store: event.store ?? null,
    environment: event.environment,
    transaction_id: event.transaction_id ?? null,
    original_transaction_id: event.original_transaction_id ?? null,
    gross_usd: grossUsd,
    takehome_percentage: round4(takehome),
    tax_percentage: round4(tax),
    net_usd: netUsd,
    commission_rate: round4(rate),
    commission_usd: commissionUsd,
    currency: event.currency ?? null,
    price_in_purchased_currency:
      typeof event.price_in_purchased_currency === 'number'
        ? round4(event.price_in_purchased_currency)
        : null,
    purchased_at: purchasedAtIso,
    available_at: availableAtIso,
    status: holdDays === 0 ? 'available' : 'pending',
    raw_event: summarizeEvent(event),
  });

  if (insertErr) {
    if (insertErr.code === '23505') {
      return { recorded: false, reason: 'duplicate_event', event_id: eventId };
    }
    throw insertErr;
  }

  return {
    recorded: true,
    event_id: eventId,
    affiliate_code: affiliate.code,
    commission_usd: commissionUsd,
  };
}

serve(async (req) => {
  // 1. SECURITY CHECK: Verify the request actually came from RevenueCat (fail closed)
  const authHeader = req.headers.get('Authorization');
  const expectedAuth = Deno.env.get('REVENUECAT_WEBHOOK_SECRET');

  if (!expectedAuth || expectedAuth.length < 8 || authHeader !== `Bearer ${expectedAuth}`) {
    return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });
  }

  // 2. Initialize Supabase with the Admin Key
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const supabase = createClient(supabaseUrl, supabaseServiceKey);

  try {
    const payload = await req.json();
    const event = payload?.event;
    if (!event) {
      return new Response(JSON.stringify({ error: "Missing event payload" }), { status: 400 });
    }
    const userId = event.app_user_id;
    if (!userId || typeof userId !== 'string' || userId.trim() === '') {
      return new Response(JSON.stringify({ error: "Invalid app_user_id" }), { status: 400 });
    }
    const eventType = event.type;

    // RevenueCat sends dates in milliseconds. We convert them to standard ISO strings for Supabase.
    const purchasedAt = event.purchased_at_ms ? new Date(event.purchased_at_ms).toISOString() : null;
    const expirationAt = event.expiration_at_ms ? new Date(event.expiration_at_ms).toISOString() : null;

    let updateData: Record<string, unknown> = {};

    if (
      eventType === 'INITIAL_PURCHASE' ||
      eventType === 'RENEWAL' ||
      eventType === 'NON_RENEWING_PURCHASE'
    ) {
      updateData.is_pro = true;
      updateData.pro_started_date = purchasedAt;
      // While active, the next payment due date is exactly the expiration date
      updateData.next_payment_due_date = expirationAt;
      updateData.pro_end_date = expirationAt;
    } else if (eventType === 'CANCELLATION') {
      // The user turned off auto-renew, but they STILL have Pro until the end of the month
      // We don't change 'is_pro' to false yet!
      updateData.next_payment_due_date = null;
      updateData.pro_end_date = expirationAt;
    } else if (eventType === 'EXPIRATION') {
      // The time actually ran out. Revoke Pro.
      updateData.is_pro = false;
      updateData.next_payment_due_date = null;
    } else {
      return new Response(JSON.stringify({ message: "Event ignored" }), { status: 200 });
    }

    // Update the user's profile with the new date object
    const { error } = await supabase
      .from('profiles')
      .update(updateData)
      .eq('id', userId);

    if (error) throw error;

    // Record affiliate commission if applicable; never fail profile sync if ledger errors
    let affiliateResult: AffiliateResult;
    try {
      affiliateResult = await recordAffiliateCommission(supabase, event);
    } catch (affErr: any) {
      console.error('Affiliate ledger error:', affErr);
      affiliateResult = {
        recorded: false,
        reason: 'ledger_error',
        error: affErr?.message ?? String(affErr),
      };
    }

    return new Response(
      JSON.stringify({ message: "Success", affiliate: affiliateResult }),
      {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      },
    );
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err?.message ?? String(err) }), { status: 500 });
  }
});
