-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_mark_setup_step(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_step jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'setupGuide') then
    raise exception 'the setup guide is off in this workspace' using errcode = '42501';
  end if;
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'step']);
  if public.setup_step_holds_secret(p_args->>'step') then
    raise exception 'this step takes credentials: the person enters them in the DesKilo app'
      using errcode = 'DKS01';
  end if;
  v_step := public.setup_step_markable(p_workspace_id, p_args->>'step');
  return jsonb_build_object('kind', 'setup_step', 'step', v_step->>'step', 'state', v_step->>'state',
    'marked', case when (v_step->>'manual')::boolean then 'done' else 'set_aside' end,
    'revision', md5(v_step::text));
end;
$function$
