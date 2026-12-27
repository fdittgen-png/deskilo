-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_out(p_workspace_id uuid, p_table text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_spec jsonb;
  v_out jsonb;
  v_currency text;
begin
  select e.value into v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  select coalesce(jsonb_object_agg(c, p_data->c), '{}'::jsonb) into v_out from jsonb_array_elements_text(v_spec->'columns') c;
  v_out := v_out || jsonb_build_object('row_key', public.configuration_row_key(p_table, p_workspace_id, (p_data->>'id')::uuid));
  if v_spec ? 'price' then
    select currency_code into v_currency from public.workspaces where id = p_workspace_id;
    v_out := v_out || jsonb_build_object('currency', v_currency);
  end if;
  if v_spec ? 'list' then return public.configuration_list_out(p_workspace_id, v_spec, p_data, v_out); end if;
  if p_table = 'service_categories' then
    v_out := v_out || jsonb_build_object('code', p_data->'code', 'built_in', p_data->'built_in', 'rooms',
      coalesce((select jsonb_agg(k order by k) from (
        select public.configuration_row_key('session_rooms', p_workspace_id, r.room_id) as k
          from public.service_category_rooms r join public.session_rooms s on s.id = r.room_id and s.retired_at is null
         where r.category_id = (p_data->>'id')::uuid and r.workspace_id = p_workspace_id) x), '[]'::jsonb));
  elsif p_table = 'services' then
    v_out := v_out || jsonb_build_object(
      'vat_rate', (select r.label from public.vat_rates r where r.id = (p_data->>'vat_rate_id')::uuid),
      'group', case when p_data->>'group_id' is not null then public.configuration_row_key('item_groups', p_workspace_id, (p_data->>'group_id')::uuid) end,
      'activity', case when p_data->>'category_id' is not null
        then public.configuration_row_key('service_categories', p_workspace_id, (p_data->>'category_id')::uuid) end);
  elsif p_table = 'session_entitlement_products' then
    v_out := v_out || jsonb_build_object(
      'activities', coalesce((select jsonb_agg(k order by k) from (
        select public.configuration_row_key('service_categories', p_workspace_id, c.value::uuid) as k
          from jsonb_array_elements_text(coalesce(nullif(p_data->'category_ids', 'null'), '[]'::jsonb)) c) x), '[]'::jsonb),
      'service', case when p_data->>'catalogue_item_id' is not null
        then public.configuration_row_key('services', p_workspace_id, (p_data->>'catalogue_item_id')::uuid) end);
  end if;
  return v_out;
end;
$function$
