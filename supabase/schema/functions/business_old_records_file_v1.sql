-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_file_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_main uuid := public.business_old_records_owner(public.business_move_owner_require(p_workspace_id));
begin
  return public.business_old_records_lines(public.business_rest_rooms(v_main)) || jsonb_build_object('format', 1, 'business', v_main,
    'name', (select w.name from public.workspaces w where w.id = v_main), 'made_at', now());
end
$function$
