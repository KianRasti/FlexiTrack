-- 015_parse_attribution_referrer.sql
--
-- Attribution was silently discarding the source of most installs.
--
-- SYMPTOM
--   44 of 53 attributed installs had source/medium/campaign = NULL, which made
--   any channel comparison impossible - and "know which channel converts" is one
--   of the campaign's controlled goals. A channel that cannot be measured cannot
--   be judged, so this quietly undermined the whole measurement plan.
--
-- ROOT CAUSE
--   The data was never actually missing. raw_referrer held it intact:
--
--     raw_referrer = 'utm_source=google-play&utm_medium=organic'    (40 installs)
--
--   The client captured the referrer but never split it into the parsed columns.
--   Every one of those installs was Google Play organic, recorded as unknown.
--
--   Note the shape: `is_organic` was already TRUE on those rows, so the row looked
--   "mostly fine" and the gap hid in the two NULL columns rather than failing
--   loudly. Query `count(*) filter (where source is null)`, not just the group-by
--   totals, when auditing attribution.
--
-- FIX
--   Done server-side on purpose, so it does not wait on an app release and so it
--   also repairs installs from older builds still in the wild.
--
--   1. A BEFORE INSERT/UPDATE trigger parses utm_* out of raw_referrer. It uses
--      coalesce against the client's value, so a correctly parsed row is never
--      overwritten - the trigger only fills gaps.
--   2. A backfill repairs rows already recorded. It only touches NULL/empty
--      columns, so it is safe to re-run.
--
-- The 4 installs that remain NULL have raw_referrer = NULL too: genuinely no
-- referrer (side-loaded, or installed before the attribution service existed).
-- Those are unknowable, not broken.
--
-- RESULT: 45 google-play/organic, 4 apps.facebook.com/referral, 4 unknown.
-- No app release required.

create or replace function public.parse_attribution_referrer()
returns trigger
language plpgsql
as $$
begin
  if new.raw_referrer is not null and length(new.raw_referrer) > 0 then
    new.source   := coalesce(nullif(new.source,   ''),
                       nullif(substring(new.raw_referrer from 'utm_source=([^&]+)'), ''));
    new.medium   := coalesce(nullif(new.medium,   ''),
                       nullif(substring(new.raw_referrer from 'utm_medium=([^&]+)'), ''));
    new.campaign := coalesce(nullif(new.campaign, ''),
                       nullif(substring(new.raw_referrer from 'utm_campaign=([^&]+)'), ''));
    new.content  := coalesce(nullif(new.content,  ''),
                       nullif(substring(new.raw_referrer from 'utm_content=([^&]+)'), ''));
  end if;
  return new;
end $$;

drop trigger if exists trg_parse_attribution on public.acquisition_attribution;
create trigger trg_parse_attribution
  before insert or update on public.acquisition_attribution
  for each row execute function public.parse_attribution_referrer();

update public.acquisition_attribution
set source   = coalesce(nullif(source,   ''),
                 nullif(substring(raw_referrer from 'utm_source=([^&]+)'), '')),
    medium   = coalesce(nullif(medium,   ''),
                 nullif(substring(raw_referrer from 'utm_medium=([^&]+)'), '')),
    campaign = coalesce(nullif(campaign, ''),
                 nullif(substring(raw_referrer from 'utm_campaign=([^&]+)'), '')),
    content  = coalesce(nullif(content,  ''),
                 nullif(substring(raw_referrer from 'utm_content=([^&]+)'), ''))
where raw_referrer is not null
  and (source is null or medium is null or campaign is null or content is null);
