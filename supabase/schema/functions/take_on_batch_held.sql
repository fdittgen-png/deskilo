-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_batch_held(p_workspace uuid, p_batch uuid, p_alone boolean)
 RETURNS take_on_batches
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches;
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'whoever works on a file is signed in');
  end if;
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace;
  if b.id is not null then
    perform public.take_on_guard(p_workspace, b.kind);
    if p_alone then perform public.take_on_alone(p_workspace); end if;
    select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace for update;
  end if;
  if b.id is null then
    perform public.take_on_any_guard(p_workspace);
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  return b;
end;
$function$
