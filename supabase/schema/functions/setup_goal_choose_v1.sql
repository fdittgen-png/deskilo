-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_choose_v1(p_workspace uuid, p_goal text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_needs text := public.setup_goal_table() -> 'needs' ->> p_goal;
  v_changed boolean;
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null, 'not allowed to choose what this business does first');
  if p_goal is null or v_needs is null and p_goal not in ('', 'none') then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'goal', 'goal', p_goal), 'this goal does not exist');
  end if;
  if v_needs is not null and not public.feature_effective(p_workspace, v_needs) then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'goal_off', 'goal', p_goal), 'the function of this goal is off');
  end if;
  v_changed := public.store_setting(p_workspace, 'business.first_goal', to_jsonb(p_goal), '', auth.uid());
  if v_changed then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set', 'member:' || auth.uid(),
            jsonb_build_object('key', 'business.first_goal', 'workspace_id', p_workspace, 'value', to_jsonb(p_goal)));
  end if;
  return jsonb_build_object('status', case when v_changed then 'saved' else 'unchanged' end, 'goal', p_goal);
end;
$function$
