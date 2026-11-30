-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sync_person_preferences()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.directory_people set preferences = preferences ||
    jsonb_build_object('format_locale',new.format_locale,'clock',new.clock,
      'time_zone_mode',new.time_zone_mode,'preferred_locale',new.preferred_locale)
    where id = new.person_id;
  return new;
end;
$function$
