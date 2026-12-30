-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_unjudged()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(t.relname::text order by t.relname), '{}') from pg_catalog.pg_class t
   where t.relnamespace = 'public'::regnamespace and t.relkind in ('r', 'p') and not t.relispartition
     and t.relname not in (select j.table_name from public.business_records_judged() j)
     and (not exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = t.oid and a.attname = 'workspace_id' and not a.attisdropped)
          or exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = t.oid and a.attname like '%\_workspace\_id' and not a.attisdropped)
          or exists (select 1 from pg_catalog.pg_constraint c join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
                      where c.contype = 'f' and c.conrelid = t.oid and c.confrelid = 'public.workspaces'::regclass and a.attname <> 'workspace_id'))
$function$
