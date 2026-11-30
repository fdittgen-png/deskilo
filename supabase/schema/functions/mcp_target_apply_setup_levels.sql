-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_apply_setup_levels(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'setupGuide') then
    raise exception 'the setup guide is off in this workspace' using errcode = '42501';
  end if;
  v := public.setup_levels_plan(p_workspace_id, p_args);
  if jsonb_array_length(v->'gaps') > 0 then
    raise exception 'a chosen level needs a higher level of another process' using errcode = '22023';
  end if;
  if v->'flags' = '{}'::jsonb then
    raise exception 'the chosen levels change nothing' using errcode = '22023';
  end if;
  return jsonb_build_object('kind', 'setup_levels', 'changes', v->'changes',
    'switch_on', v->'switch_on', 'switch_off', v->'switch_off', 'revision', v->>'revision');
end;
$function$
