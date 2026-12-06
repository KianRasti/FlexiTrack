-- 014_grant_update_on_profiles.sql
--
-- Fixes Postgres error 42501 (insufficient_privilege) on Google sign-in.
--
-- SYMPTOM
--   Signing in with Google failed with 42501. Email/password and anonymous
--   sign-in were unaffected.
--
-- ROOT CAUSE
--   lib/services/auth_service.dart, in signInWithGoogle(), upserts the profile
--   immediately after signInWithIdToken():
--
--     await _supabase.from('profiles').upsert({
--       'id': user.id, 'full_name': displayName,
--       'username': emailPrefix, 'email': user.email,
--     });
--
--   `upsert` compiles to INSERT ... ON CONFLICT (id) DO UPDATE. The
--   on_auth_user_created trigger has already inserted the profile row, so the
--   statement always takes the DO UPDATE path -- and that branch requires the
--   TABLE-LEVEL `UPDATE` privilege on public.profiles.
--
--   Neither `anon` nor `authenticated` held it. They held SELECT, INSERT and
--   DELETE only. Postgres therefore rejected the statement with
--   42501 permission denied for table profiles *before* RLS was evaluated, so
--   no policy could have saved it:
--
--     has_table_privilege('authenticated','public.profiles','UPDATE') = false
--
--   The trigger itself was never the problem -- handle_new_user() is
--   SECURITY DEFINER and runs as the function owner, which does hold UPDATE.
--   That is exactly why row creation worked while the client enrichment failed.
--
--   The policy named "Users can manage own profile" described an intent the
--   database could never honour: it was scoped TO authenticated with no matching
--   GRANT, so it could never fire.
--
-- ALSO FIXED (unreported, same root cause)
--   Anonymous sessions were silently failing the same way. Any profiles UPDATE
--   from an anonymous user -- including the free-AI-analysis counter written by
--   AppState.consumeAnalysisToken() and the player-name write in
--   app_state.dart -- was rejected. Widening both the grant and the policy to
--   cover anonymous sessions repairs those paths too.
--
-- SAFETY
--   The auth.uid() = id predicate is what makes this safe, not the role list. A
--   request carrying no JWT has auth.uid() = NULL, NULL = id evaluates to NULL
--   (not true), and no row is matched -- so an unauthenticated caller can never
--   touch a profile. Widening TO public also matches the pre-existing INSERT
--   policy ("Users can insert own profile"), which was already TO public.

grant update on public.profiles to authenticated;
grant update on public.profiles to anon;

drop policy if exists "Users can manage own profile" on public.profiles;
create policy "Users can manage own profile" on public.profiles
  for update
  to public
  using (auth.uid() = id)
  with check (auth.uid() = id);
