-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_files_still_v1(p_lease uuid, p_bucket text, p_names text[])
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(distinct f.name order by f.name), '{}')
    from public.business_old_records r cross join lateral public.business_old_files(r.rooms) f
   where r.rows_gone_at is not null and r.done_at is null and not public.business_here_again(r.rooms) and f.bucket = p_bucket and f.name = any (p_names)
     and exists (select 1 from public.maintenance_state s where s.job = 'old-records-files' and s.lease_token = p_lease and s.lease_until > now())
$function$
