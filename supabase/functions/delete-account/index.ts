// delete-account
// ==============
// Permanently deletes the CALLING user's account and all their data.
//
// Why this exists
// ---------------
// Play requires apps that offer account creation to offer ACCOUNT deletion, not
// just data deletion. The client used to delete its own data rows and sign out,
// but a client cannot remove its own row from auth.users - that needs the
// service role. So the account record survived "delete my account", leaving the
// user's email and identity orphaned in auth.users.
//
// Security model
// --------------
//  * The caller's identity comes ONLY from their verified JWT. The request body
//    is ignored entirely - there is no userId parameter to forge. One user can
//    therefore never delete another's account.
//  * The token is validated by auth.getUser(jwt) before anything happens.
//  * The service role is used solely for the privileged deletions, and never
//    leaves this function.
//
// Deletion order matters: dependent rows first, then the auth user last, so a
// mid-way failure leaves a still-deletable account rather than orphaned data.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const authHeader = req.headers.get("Authorization") ?? "";
  const jwt = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  if (!jwt) return json({ error: "Unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !serviceKey) {
    // Distinguished from a bad token on purpose: a misconfigured function would
    // otherwise look identical to an unauthenticated caller.
    return json({ error: "Server misconfiguration" }, 503);
  }

  const admin = createClient(url, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // 1. Who is this? Taken from the verified token, never from the body.
  const { data: userData, error: userErr } = await admin.auth.getUser(jwt);
  const user = userData?.user;
  if (userErr || !user) return json({ error: "Unauthorized" }, 401);

  const uid = user.id;
  const deleted: Record<string, number> = {};

  // Deletion order is dictated by the foreign keys, which are a mix of CASCADE
  // and NO ACTION:
  //
  //   profiles  <-CASCADE--  trackers, app_feedback, pulse_telemetry
  //   profiles  <-SET NULL-  waitlist_leads
  //   profiles  <-NO ACTION- categories        <-- blocks the profile delete
  //   trackers  <-CASCADE--  entries, tracker_goals, tracker_achievements
  //   trackers  <-NO ACTION- categories
  //
  // So: children of trackers, then trackers, then categories (which would
  // otherwise block profiles), then profiles (cascading the rest), then the auth
  // user. Deleting profiles before categories raises a foreign-key violation and
  // silently leaves the profile behind.
  const steps: Array<[string, string, { trackerIds?: string[]; email?: string | null }]> = [
    ["entries", "tracker_id", { trackerIds: [] }],
    ["tracker_goals", "tracker_id", { trackerIds: [] }],
    ["tracker_achievements", "tracker_id", { trackerIds: [] }],
    ["trackers", "user_id", {}],
    ["categories", "user_id", {}],
    ["user_purchases", "user_id", {}],
    ["focus_logs", "user_id", {}],
    ["ai_chat_usage", "user_id", {}],
    ["acquisition_attribution", "user_id", {}],
    ["app_feedback", "user_id", {}],
    ["waitlist_leads", "user_id", {}],
    ["profiles", "id", {}],
  ];

  try {
    const { data: trackers } = await admin.from("trackers").select("id").eq("user_id", uid);
    const trackerIds = (trackers ?? []).map((t: { id: string }) => t.id);

    // Waitlist leads that were captured before signup carry an email but no
    // user_id, so match on both - otherwise a deletion request would leave the
    // person's email sitting in the marketing table.
    if (user.email) {
      const { count } = await admin
        .from("waitlist_leads")
        .delete({ count: "exact" })
        .eq("email", user.email);
      if (count) deleted["waitlist_leads_by_email"] = count;
    }

    for (const [table, col, opts] of steps) {
      if (opts.trackerIds && trackerIds.length === 0) {
        deleted[table] = 0;
        continue;
      }
      const query = admin.from(table).delete({ count: "exact" });
      const { count, error } = opts.trackerIds
        ? await query.in("tracker_id", trackerIds)
        : await query.eq(col, uid);
      // A failure on one table must not abort the whole deletion - but it is
      // logged loudly, because a skipped step can orphan data.
      if (error) {
        console.error(`delete-account: FAILED ${table}: ${error.message}`);
        deleted[`FAILED_${table}`] = -1;
        continue;
      }
      deleted[table] = count ?? 0;
    }

    // Verify the profile is actually gone before touching the auth user: if it
    // survived, an FK is still holding it and removing the auth user would
    // strand it permanently.
    const { data: leftover } = await admin.from("profiles").select("id").eq("id", uid).maybeSingle();
    if (leftover) {
      return json({
        error: "Profile could not be removed (foreign key still referencing it); account left intact",
        deleted,
      }, 500);
    }

    // 4. Finally the auth user - the part a client could never do.
    const { error: authDelErr } = await admin.auth.admin.deleteUser(uid);
    if (authDelErr) {
      return json({ error: `Data deleted but account removal failed: ${authDelErr.message}` }, 500);
    }

    console.log(`delete-account: removed user ${uid}; ${JSON.stringify(deleted)}`);
    return json({ success: true, deleted });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    console.error(`delete-account failed for ${uid}: ${message}`);
    return json({ error: message }, 500);
  }
});
