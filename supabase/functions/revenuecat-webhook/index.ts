import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2"

serve(async (req) => {
  // 1. SECURITY CHECK: Verify the request actually came from RevenueCat
  const authHeader = req.headers.get('Authorization');
  const expectedAuth = Deno.env.get('REVENUECAT_WEBHOOK_SECRET');

  // If the secret doesn't match, instantly reject the request
  if (authHeader !== `Bearer ${expectedAuth}`) {
    return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });
  }

  // 2. Initialize Supabase with the Admin Key
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const supabase = createClient(supabaseUrl, supabaseServiceKey);
try {
    const payload = await req.json();
    const event = payload.event;
    const userId = event.app_user_id;
    const eventType = event.type;

    // RevenueCat sends dates in milliseconds. We convert them to standard ISO strings for Supabase.
    const purchasedAt = event.purchased_at_ms ? new Date(event.purchased_at_ms).toISOString() : null;
    const expirationAt = event.expiration_at_ms ? new Date(event.expiration_at_ms).toISOString() : null;

    let updateData: any = {};

    if (eventType === 'INITIAL_PURCHASE' || eventType === 'RENEWAL') {
      updateData.is_pro = true;
      updateData.pro_started_date = purchasedAt;
      // While active, the next payment due date is exactly the expiration date
      updateData.next_payment_due_date = expirationAt; 
      updateData.pro_end_date = expirationAt;
      
    } else if (eventType === 'CANCELLATION') {
      // The user turned off auto-renew, but they STILL have Pro until the end of the month
      // We don't change 'is_pro' to false yet!
      updateData.next_payment_due_date = null; // No longer due because they canceled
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

    return new Response(JSON.stringify({ message: "Success" }), { status: 200 });

  } catch (err) {
    return new Response(JSON.stringify({ error: err.message }), { status: 500 });
  }
});