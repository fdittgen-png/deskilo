-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_service_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(new.value #>> '{}', '') <> '' and not exists (
       select 1 from public.services s
        where s.workspace_id = new.workspace_id and s.id::text = new.value #>> '{}' and s.active) then
    perform public.refuse('DKO17', '{"reason": "service_unknown"}'::jsonb, 'the service a room is hired as is not one in use here');
  end if;
  return new;
end;
$function$
