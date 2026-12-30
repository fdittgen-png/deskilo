-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_settings_import(p_workspace_id uuid, p_ws jsonb, p_rows jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_code text; v_kind text := nullif(p_ws->>'business_kind', '');
  v_own text := public.setup_main_kind(p_workspace_id); d public.setting_definitions;
begin
  if v_kind is not null then
    if not exists (select 1 from public.business_kinds k where k.code = v_kind and k.active) then v_code := 'unknown_here';
    elsif p_mode = 'merge' and coalesce(v_own, '') not in ('', v_kind) then v_code := 'kept_here';
    elsif exists (select 1 from public.setting_definitions f where f.key in ('business.kind', 'business.more_kinds')
                    and not public.has_permission(p_workspace_id, f.edit_permission)) then v_code := 'permission';
    else
      perform public.store_setting(p_workspace_id, 'business.kind', to_jsonb(v_kind), '', auth.uid());
      if p_ws->>'business_more_kinds' is not null and (p_mode = 'mirror' or coalesce(public.setting_value(p_workspace_id, 'business.more_kinds') #>> '{}', '') = '') then
        perform public.store_setting(p_workspace_id, 'business.more_kinds', to_jsonb(p_ws->>'business_more_kinds'), '', auth.uid());
      end if;
    end if;
    if v_code is not null then
      v_out := v_out || jsonb_build_object('entity', 'business_kinds', 'code', v_code, 'name', v_kind, 'reason',
        case v_code when 'kept_here' then 'this business already says what kind it is, and keeps it'
          when 'permission' then 'the setting stays as it is here' else 'this installation has no such kind of business' end);
    end if;
  end if;
  for v_row in select value from jsonb_array_elements(case when jsonb_typeof(p_rows) = 'array' then p_rows else '[]'::jsonb end) loop
    select * into d from public.setting_definitions where key = v_row->>'key';
    v_code := case when d.key is null or not public.configuration_setting_travels(d.key) then 'not_carried'
      when not public.has_permission(p_workspace_id, d.edit_permission) then 'permission'
      when public.setting_value_problem(d.type, v_row->'value', d.min_value, d.max_value, d.floor_value, d.choices) is not null then 'value' end;
    if v_code is null then
      perform public.store_setting(p_workspace_id, d.key, v_row->'value', '', auth.uid());
    else
      v_out := v_out || jsonb_build_object('entity', 'business_settings', 'code', v_code, 'name', v_row->>'key', 'reason', 'the setting stays as it is here');
    end if;
  end loop;
  -- a deployment also closes what the other side does not set; closing a setting asks for the same right as writing it
  if p_mode = 'mirror' and jsonb_typeof(p_rows) = 'array' then
    for d in select f.* from public.setting_values s join public.setting_definitions f on f.key = s.key
              where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.valid_to is null and public.configuration_setting_travels(s.key)
                and not exists (select 1 from jsonb_array_elements(p_rows) e where e.value->>'key' = s.key) order by f.key loop
      if public.has_permission(p_workspace_id, d.edit_permission) then
        update public.setting_values s set valid_to = public.business_now(p_workspace_id)
         where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.key = d.key and s.valid_to is null;
      else
        v_out := v_out || jsonb_build_object('entity', 'business_settings', 'code', 'permission', 'name', d.key, 'reason', 'the setting stays as it is here');
      end if;
    end loop;
  end if;
  return v_out;
end;
$function$
