-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_setup_levels(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id']);
begin
  if v_refusal is not null then return v_refusal; end if;
  return public.mcp_outcome('completed', public.setup_level_catalogue() || jsonb_build_object(
    'current', public.setup_current_levels_on(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id), public.business_country_day(c.workspace_id)),
    -- #3704 each addition on, off or partial (some of its features on: kept until switched)
    'current_additions', public.setup_current_additions_on(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id), public.business_country_day(c.workspace_id))));
end;
$function$
