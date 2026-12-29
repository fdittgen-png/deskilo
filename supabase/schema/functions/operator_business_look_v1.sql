-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_business_look_v1(p_business text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_typed text := lower(btrim(coalesce(p_business, '')));
  v_rooms uuid[];
  v_main uuid;
begin
  perform public.instance_operator_require(true);
  if v_typed !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'unknown_business'), 'there is no business with this id on this server');
  end if;
  v_rooms := public.business_rest_rooms(v_typed::uuid);
  v_main := public.business_rest_main_room(v_rooms);
  return jsonb_build_object('business_id', v_main, 'name', (select w.name from public.workspaces w where w.id = v_main),
                            'has_test_room', cardinality(v_rooms) > 1, 'left', public.business_rest_obstacles(v_rooms));
end
$function$
