-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_files(p_rooms uuid[])
 RETURNS TABLE(bucket text, name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.bucket_id, o.name from storage.objects o
   where o.bucket_id in (select j.bucket from public.business_buckets_judged() j where j.goes) and split_part(o.name, '/', 1) = any (select x::text from unnest(p_rooms) x)
$function$
