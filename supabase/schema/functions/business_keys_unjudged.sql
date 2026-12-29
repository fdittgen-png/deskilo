-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_keys_unjudged()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with judged as materialized (select * from public.business_records_judged())
  select coalesce(array_agg(distinct a.relname || '.' || c.attname order by a.relname || '.' || c.attname), '{}')
    from pg_catalog.pg_constraint k join pg_catalog.pg_class a on a.oid = k.conrelid join pg_catalog.pg_class b on b.oid = k.confrelid
    join pg_catalog.pg_attribute c on c.attrelid = k.conrelid and c.attnum = any (coalesce(k.confdelsetcols, k.conkey))
    join judged j on j.table_name = a.relname
    left join judged p on p.table_name = b.relname
   where k.contype = 'f' and k.confdeltype in ('c', 'n', 'd') and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace
     and (j.condition is null or j.condition like 'public.business_shared_left(%') and (p.table_name is null or p.condition is not null)
     and not exists (select 1 from public.business_keys_judged() x where x.table_name = a.relname and x.column_name = c.attname)
$function$
