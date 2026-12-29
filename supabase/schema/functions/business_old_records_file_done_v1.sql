-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_file_done_v1(p_workspace_id uuid, p_lines bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.business_old_records := public.business_old_records_take(p_workspace_id);
begin
  perform public.business_move_owner_require(p_workspace_id);
  update public.business_old_records set file_lines = p_lines, file_at = case when p_lines is not null then now() end,
         file_waived_at = case when p_lines is null then now() end where departure_id = r.departure_id;
  return public.business_old_records_v1(p_workspace_id);
end
$function$
