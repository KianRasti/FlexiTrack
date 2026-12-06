-- Migration 011: Security Hardening & Performance Indexes

-- 1. Profile column-level security: lock down is_pro, coins, and trophy_count from direct client tampering
DROP POLICY IF EXISTS "Users can manage own profile" ON public.profiles;
REVOKE UPDATE ON public.profiles FROM anon, authenticated;
GRANT UPDATE (full_name, username, display_name, avatar_url, avatar_state, equipped_icon_id) 
  ON public.profiles TO authenticated;

CREATE POLICY "Users can manage own profile" ON public.profiles
  FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = id)
  WITH CHECK ((SELECT auth.uid()) = id);

-- 2. Award coins helper RPC for server-validated gamification rewards
CREATE OR REPLACE FUNCTION public.award_user_coins(amount INT, reason TEXT)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  new_coins INT;
BEGIN
  IF amount <= 0 OR amount > 1000 THEN
    RAISE EXCEPTION 'Invalid coin reward amount';
  END IF;
  UPDATE public.profiles
  SET coins = COALESCE(coins, 0) + amount
  WHERE id = auth.uid()
  RETURNING coins INTO new_coins;
  RETURN new_coins;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.award_user_coins(integer, text) FROM anon;

-- 3. Security Advisor Remediations: Mutable search_path & execute permissions
ALTER FUNCTION public.handle_new_user() SET search_path = public, pg_temp;
ALTER FUNCTION public.upsert_focus_log SET search_path = public, pg_temp;
ALTER FUNCTION public.evaluate_tracker_achievements(uuid, uuid) SET search_path = public, pg_temp;
REVOKE EXECUTE ON FUNCTION public.evaluate_tracker_achievements(uuid, uuid) FROM anon;

-- 4. Compound Indexes for Chart and Dashboard Query Acceleration
CREATE INDEX IF NOT EXISTS idx_entries_tracker_created 
  ON public.entries (tracker_id, created_at DESC) 
  WHERE (is_deleted = false OR is_deleted IS NULL);

CREATE INDEX IF NOT EXISTS idx_entries_tracker_deleted 
  ON public.entries (tracker_id, is_deleted);

CREATE INDEX IF NOT EXISTS idx_trackers_user_created 
  ON public.trackers (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_tracker_goals_tracker_id 
  ON public.tracker_goals (tracker_id);

CREATE INDEX IF NOT EXISTS idx_tracker_achievements_tracker_id 
  ON public.tracker_achievements (tracker_id);

CREATE INDEX IF NOT EXISTS idx_tracker_achievements_user_id 
  ON public.tracker_achievements (user_id);

-- 5. Foreign Key Covering Indexes
CREATE INDEX IF NOT EXISTS idx_trackers_category_id ON public.trackers(category_id);
CREATE INDEX IF NOT EXISTS idx_categories_user_id ON public.categories(user_id);
CREATE INDEX IF NOT EXISTS idx_user_purchases_item_id ON public.user_purchases(item_id);
CREATE INDEX IF NOT EXISTS idx_app_feedback_user_id ON public.app_feedback(user_id);
CREATE INDEX IF NOT EXISTS idx_pulse_telemetry_user_id ON public.pulse_telemetry(user_id);
CREATE INDEX IF NOT EXISTS idx_waitlist_leads_user_id ON public.waitlist_leads(user_id);

-- 6. RLS Policy JWT Caching (Avoid per-row auth.uid() execution)
DROP POLICY IF EXISTS "Users manage own trackers" ON public.trackers;
CREATE POLICY "Users manage own trackers" ON public.trackers
  FOR ALL TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);
