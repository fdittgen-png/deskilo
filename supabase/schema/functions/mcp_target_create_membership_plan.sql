-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_create_membership_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_percent int;
  v_before jsonb;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'percent']);
  v_percent := (p_args->>'percent')::int;
  select subscription_levels into v_before from public.workspaces where id = p_workspace_id;
  begin
    perform public.create_subscription_level(p_workspace_id, v_percent);
    raise exception 'probe' using errcode = 'DKP01';
  exception
    when sqlstate 'DKP01' then null;
    when sqlstate '55000' then
      raise exception 'money is switched off in this space' using errcode = '42501';
    when sqlstate '23505' then
      raise exception 'this subscription level is already offered' using errcode = '22023';
  end;
  return jsonb_build_object('kind', 'membership_plan', 'percent', v_percent,
    'changes', jsonb_build_array(jsonb_build_object('field', 'subscription_level', 'from', null, 'to', v_percent)),
    'revision', md5(coalesce(v_before::text, '')));
end;
$function$
