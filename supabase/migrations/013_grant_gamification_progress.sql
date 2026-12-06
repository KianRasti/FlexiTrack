-- ============================================================================
-- Migration 013: Grant Gamification Progress Columns on Profiles & Sync RPC
-- ============================================================================
-- Ensures signed-in users can update streak_count, trophy_count, and last_active_date
-- so Quest Stage milestones and daily streaks persist rigidly across devices in Supabase.

-- 1. Ensure entries table has system_created_at for accurate multi-device timestamp parity
ALTER TABLE public.entries ADD COLUMN IF NOT EXISTS system_created_at TIMESTAMPTZ DEFAULT NULL;

-- 2. Grant permissions on gamification fields
GRANT UPDATE (streak_count, last_active_date, trophy_count) 
  ON public.profiles TO authenticated;

-- 3. Dedicated gamification sync RPC
CREATE OR REPLACE FUNCTION public.sync_user_gamification(
  p_streak_count INT DEFAULT NULL,
  p_trophy_count INT DEFAULT NULL,
  p_last_active_date TIMESTAMPTZ DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  UPDATE public.profiles
  SET 
    streak_count = COALESCE(p_streak_count, streak_count),
    trophy_count = COALESCE(p_trophy_count, trophy_count),
    last_active_date = COALESCE(p_last_active_date, last_active_date)
  WHERE id = auth.uid();
END;
$$;

GRANT EXECUTE ON FUNCTION public.sync_user_gamification TO authenticated;
