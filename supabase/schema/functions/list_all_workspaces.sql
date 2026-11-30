-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.list_all_workspaces()
 RETURNS TABLE(id uuid, name text, environment text, pair_id uuid, member_count bigint, owner_count bigint, is_member boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_platform_owner() then raise exception 'platform owners only' using errcode = 'DKN01'; end if;
  return query
    select w.id, w.name, w.environment, w.pair_id,
           (select count(*) from public.members m where m.workspace_id = w.id and m.status = 'active'),
           (select count(*) from public.members m where m.workspace_id = w.id and m.is_owner),
           exists (select 1 from public.members m where m.workspace_id = w.id and m.user_id = auth.uid())
      from public.workspaces w
     -- The pair sorts together, dev before prod, so the client's
     -- grouping never has to reorder what it was handed.
     order by w.name, w.pair_id nulls first, w.environment;
end;
$function$
