-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_save_look_scenario_v1(p_file jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_problem text;
begin
  perform public.instance_operator_require(true);
  v_problem := public.look_scenario_problem(p_file);
  if v_problem is null and octet_length(p_file::text) > 200000 then v_problem := 'format'; end if;
  if v_problem is null and exists (
       select 1 from public.shown_businesses s join public.workspaces w on w.id = s.workspace_id
        where s.scenario_key = p_file ->> 'key'
          and not exists (select 1 from jsonb_array_elements(p_file -> 'businesses') b where b ->> 'name' = w.name)) then
    v_problem := 'shown_business_missing';
  end if;
  if v_problem is not null then
    perform public.refuse('DKR37', jsonb_build_object('reason', 'scenario', 'part', v_problem), 'this file is not a scenario: ' || v_problem);
  end if;
  insert into public.look_scenarios as s (key, file, saved_by) values (p_file ->> 'key', p_file, auth.uid())
  on conflict (key) do update set file = excluded.file, saved_at = now(), saved_by = excluded.saved_by; -- real time: when the file was saved
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'look_scenario_saved', 'instance_operator:' || auth.uid(), jsonb_build_object('scenario', p_file ->> 'key'));
  return jsonb_build_object('key', p_file ->> 'key');
end
$function$
