-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.validate_workspace_timezone()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.timezone ~ '^[A-Za-z_/]+$' and public.time_zone_name_exact(new.timezone) then
    return new;
  end if;
  if not exists (select 1 from pg_timezone_names where name = new.timezone) then
    raise exception 'unknown time zone: %', new.timezone
      using hint = 'use an IANA name such as Europe/Paris';
  end if;
  return new;
end;
$function$
