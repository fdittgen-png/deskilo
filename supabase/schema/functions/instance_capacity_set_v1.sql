-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_capacity_set_v1(p_limit integer, p_new_businesses text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_set record;
  v_problem text;
begin
  perform public.instance_operator_require(true);
  for v_set in
    select d.*, x.value, x.reason
      from (values (1, 'instance.max_businesses', to_jsonb(p_limit), 'limit'),
                   (2, 'instance.new_businesses', to_jsonb(p_new_businesses), 'new_businesses')) x(place, key, value, reason)
      join public.setting_definitions d on d.key = x.key
     order by x.place
  loop
    v_problem := public.setting_value_problem(v_set.type, v_set.value, v_set.min_value, v_set.max_value, v_set.floor_value, v_set.choices);
    if v_problem is not null then
      perform public.refuse('DKS02', jsonb_build_object('reason', v_set.reason), v_set.key || ': ' || v_problem);
    end if;
    if public.store_setting(null, v_set.key, v_set.value, '', auth.uid()) then
      insert into public.database_authority_audit (installation_id, action, actor, detail)
      values (public.installation_id(), 'setting_set', 'instance_operator:' || auth.uid(),
              jsonb_build_object('key', v_set.key, 'workspace_id', null, 'value', v_set.value));
    end if;
  end loop;
  return public.instance_capacity_v1();
end;
$function$
