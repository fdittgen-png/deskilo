-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_person_named(p_person uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  k record;
  v boolean;
begin
  for k in select c.conrelid::regclass as holder, a.attname from pg_catalog.pg_constraint c
             join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
            where c.contype = 'f' and c.confrelid = 'public.directory_people'::regclass loop
    execute format('select exists (select 1 from %s where %I = $1)', k.holder, k.attname) into v using p_person;
    if v then return true; end if;
  end loop;
  return false;
end
$function$
