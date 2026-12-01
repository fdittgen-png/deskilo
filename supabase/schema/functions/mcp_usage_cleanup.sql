-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_usage_cleanup(p_keep_days integer DEFAULT 90)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_cutoff timestamptz := now() - make_interval(days => greatest(coalesce(p_keep_days, 90), 30));
  v_deleted integer;
begin
  with doomed as (
    select id from public.mcp_usage
     where created_at < v_cutoff
     order by created_at
     limit 10000
     for update skip locked)
  delete from public.mcp_usage u using doomed d where u.id = d.id;
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$function$
