-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_kinds_profile_version()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.profile_digest := encode(sha256(convert_to(new.feature_profile::text, 'UTF8')), 'hex');
  if tg_op = 'UPDATE' and new.feature_profile is distinct from old.feature_profile then
    new.profile_version := old.profile_version + 1;
  end if;
  return new;
end;
$function$
