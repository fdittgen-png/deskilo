-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rollback_deployment(p_deployment_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_d public.deployments;
begin
  select * into v_d from public.deployments where id = p_deployment_id;
  if v_d.id is null then raise exception 'unknown deployment'; end if;
  if v_d.rolled_back_at is not null then raise exception 'already rolled back'; end if;
  if not public.may_deploy(v_d.from_workspace_id, v_d.to_workspace_id) then raise exception 'not allowed to deploy in this direction'; end if;
  if exists (select 1 from public.deployments d where d.pair_id = v_d.pair_id and d.to_workspace_id = v_d.to_workspace_id
              and d.created_at > v_d.created_at and d.rolled_back_at is null) then
    raise exception 'a later deployment stands on this side; roll that one back first';
  end if;
  perform set_config('deskilo.deploying', v_d.from_workspace_id::text || ':' || v_d.to_workspace_id::text, true);
  perform public.import_workspace_configuration(v_d.to_workspace_id, v_d.before - 'tables' || jsonb_build_object('plan_follows', v_d.before->'tables' ? 'floor_plan') || jsonb_build_object('tables', (v_d.before->'tables') - 'floor_plan'), 'mirror');
  if v_d.before->'tables' ? 'floor_plan' then
    perform public.merge_floor_plan(v_d.to_workspace_id, v_d.before->'tables'->'floor_plan');
    perform public.configuration_lists_import(v_d.to_workspace_id, v_d.before->'tables', 'mirror', true);
  end if;
  update public.deployments set rolled_back_at = now() where id = p_deployment_id;
end;
$function$
