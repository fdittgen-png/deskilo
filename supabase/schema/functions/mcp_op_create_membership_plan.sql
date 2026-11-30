-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_create_membership_plan(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_percent int;
begin
  begin
    perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'percent']);
  exception when sqlstate 'DKS01' then
    return public.mcp_outcome('denied', null, 'secret_in_app_only');
  end;
  if not public.has_permission(c.workspace_id, 'manageBilling') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v_percent := (p_args->>'percent')::int;
  begin
    perform public.create_subscription_level(c.workspace_id, v_percent);
  exception
    when insufficient_privilege then
      return public.mcp_outcome('denied', null, 'forbidden');
    when sqlstate '55000' then
      return public.mcp_outcome('denied', null, 'not_exposed');
  end;
  return public.mcp_outcome('completed', jsonb_build_object('created', true, 'percent', v_percent));
end;
$function$
