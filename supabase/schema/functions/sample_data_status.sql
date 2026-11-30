-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sample_data_status(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_batch public.sample_data_batches;
begin
  perform public.sample_data_guard(p_workspace_id);
  select * into v_batch from public.sample_data_batches b
   where b.workspace_id = p_workspace_id and b.cleared_at is null;
  if v_batch.id is null then return null; end if;
  return public.sample_data_json(v_batch);
end;
$function$
