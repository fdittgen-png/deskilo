-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_directory_person()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' then
    insert into public.directory_people default values returning id into new.person_id;
  elsif new.person_id is distinct from old.person_id then
    raise exception 'person identity is immutable';
  end if;
  return new;
end;
$function$
