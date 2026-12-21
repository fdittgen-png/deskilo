-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sessions_notices()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.state = 'cancelled' and old.state is distinct from 'cancelled' and new.state_reason = 'below_minimum' then
    perform public.session_practitioner_notice(new, null, 'session_below_minimum', 'r' || new.revision);
  end if;
  return null;
end;
$function$
