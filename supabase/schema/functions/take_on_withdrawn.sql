-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_withdrawn(p_workspace uuid, p_kind text, p_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with had as (
    select distinct r.former_id id
      from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
     where r.workspace_id = p_workspace and b.kind = p_kind and r.former_id is not null
       and (p_ids is null or r.former_id = any (p_ids))
       and not exists (select 1 from public.take_on_rows s where s.record_id = r.former_id and s.verdict = 'accepted')
  )
  select s.id from public.take_on_standing(p_kind, (select array_agg(id) from had)) s where s.archived;
$function$
