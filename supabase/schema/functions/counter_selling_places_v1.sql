-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_selling_places_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_default uuid;
begin
  perform public.counter_till_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageSites') then
    raise exception 'not allowed to manage the tills' using errcode = 'DKN01';
  end if;
  v_default := public.counter_selling_place(p_workspace_id, null);
  return jsonb_build_object(
    'default_code', coalesce(nullif(btrim(public.setting_value(p_workspace_id, 'counter.selling_place') #>> '{}'), ''), 'MAIN'),
    'default_place_id', v_default,
    'places', coalesce((
      select jsonb_agg(jsonb_build_object('id', sl.id, 'code', sl.code, 'name', sl.name,
                                          'path', to_jsonb(string_to_array(sl.address_path, chr(31))))
                       order by sl.address_path, sl.id)
        from public.stock_locations sl
       where sl.workspace_id = p_workspace_id and public.counter_selling_place_ok(p_workspace_id, sl.id)), '[]'::jsonb));
end
$function$
