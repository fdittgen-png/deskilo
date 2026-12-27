-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_batch_read(p_workspace uuid, p_batch uuid)
 RETURNS take_on_batches
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches;
begin
  perform public.take_on_any_guard(p_workspace);
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace;
  if b.id is null or not public.take_on_may(p_workspace, b.kind) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  return b;
end;
$function$
