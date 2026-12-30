-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_people_of(p_rooms uuid[])
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  k record;
  v_some uuid[];
  v uuid[] := '{}';
begin
  for k in select o.table_name, o.condition, a.attname from public.business_records_order() o
             join pg_catalog.pg_constraint c on c.conrelid = format('public.%I', o.table_name)::regclass and c.contype = 'f' and c.confrelid = 'public.directory_people'::regclass
             join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1] loop
    execute format('select array_agg(distinct %1$I) from public.%2$I where %1$I is not null and (%3$s)', k.attname, k.table_name, k.condition) into v_some using p_rooms;
    v := v || coalesce(v_some, '{}');
  end loop;
  return array(select distinct p from unnest(v) p order by p);
end
$function$
