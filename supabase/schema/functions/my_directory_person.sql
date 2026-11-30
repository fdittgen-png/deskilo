-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_directory_person()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_person uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select person_id into v_person from public.profiles where id = auth.uid();
  return v_person;
end;
$function$
