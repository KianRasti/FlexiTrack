-- ============================================================================
-- Migration 013: Normalise Google Play's organic referrer in the funnel view
-- ============================================================================
-- Problem
--   Google Play auto-appends `utm_source=google-play&utm_medium=organic` to the
--   referrer of installs that arrive organically from the Play Store. App builds
--   up to and including 2.0.0+35 stored that verbatim as a real campaign source,
--   so organic installs were attributed to a phantom source called "google-play"
--   and counted as non-organic. Observed live: 11 of 13 rows misclassified.
--
-- Why fix it here as well as in the app
--   The app is fixed from the next build onward, but builds already in the wild
--   (1.0.0, 2.0.0, 2.0.0+35) will keep writing the raw Play value. Normalising
--   in the view means every consumer — the Google Apps Script dashboard, ad-hoc
--   queries, future integrations — reports correctly regardless of app version.
--
-- The app-side fix (lib/services/acquisition_service.dart) stops new bad rows
-- from being written at all; this is the defensive layer.
--
-- raw_referrer and source_raw are preserved for forensic auditing, so nothing is
-- lost — only the reporting `source` is normalised.
-- ============================================================================

CREATE OR REPLACE VIEW public.acquisition_funnel
WITH (security_invoker = true) AS
SELECT
  a.install_id,
  a.user_id,

  -- Reporting source: Play's organic marker folds into '(organic)'.
  CASE
    WHEN lower(coalesce(a.medium, '')) = 'organic'
      OR lower(coalesce(a.source, '')) = 'google-play'
      THEN '(organic)'
    ELSE coalesce(a.source, '(organic)')
  END                                  AS source,
  a.medium,
  a.campaign,
  a.content,
  a.is_organic,
  a.is_anonymous,
  a.platform,
  a.app_version,
  a.created_at                         AS first_seen_at,
  coalesce(p.is_pro, false)            AS is_pro,
  p.pro_started_date,
  p.pro_end_date,
  p.next_payment_due_date,
  (a.is_anonymous = false)             AS registered,

  -- Verbatim stored value, kept for auditing. Appended last: CREATE OR REPLACE
  -- VIEW cannot insert a column mid-list (error 42P16).
  a.source                             AS source_raw
FROM public.acquisition_attribution a
LEFT JOIN public.profiles p ON p.id = a.user_id;

COMMENT ON VIEW public.acquisition_funnel IS
  'Install -> registration -> paid status per acquisition source. Folds Google Play''s auto-generated organic referrer into (organic). Read with service_role for the dashboard.';

-- Admin/service contexts only; regular app clients use the table directly.
REVOKE ALL ON public.acquisition_funnel FROM anon, authenticated;
GRANT SELECT ON public.acquisition_funnel TO service_role;
