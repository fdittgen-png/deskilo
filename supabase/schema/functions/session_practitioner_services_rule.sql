-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_services_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.services s
                  where s.id = new.service_id and s.workspace_id = new.workspace_id and s.offered_as is not null) then
    raise exception 'a practitioner gives a service offered as a session' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  return new;
end;
$function$
