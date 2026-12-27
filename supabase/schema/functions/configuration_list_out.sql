-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_out(p_workspace_id uuid, p_spec jsonb, p_data jsonb, p_out jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb := p_out; r record; v_table text := p_spec->>'table'; w public.workspaces;
begin
  select * into w from public.workspaces where id = p_workspace_id;
  if p_spec ? 'money' then v_out := v_out || jsonb_build_object('currency', w.currency_code); end if;
  if p_spec ? 'rates' then v_out := v_out || jsonb_build_object('country', w.country_code); end if;
  if p_spec ? 'coded' then v_out := v_out || jsonb_build_object('code', p_data->'code', 'built_in', p_data->'built_in'); end if;
  for r in select key, value #>> '{}' as col from jsonb_each(coalesce(p_spec->'vat', '{}'::jsonb)) loop
    v_out := v_out || jsonb_build_object(r.key, (select v.label from public.vat_rates v where v.id = (p_data->>r.col)::uuid));
  end loop;
  for r in select key, value->>0 as target, value->>1 as col from jsonb_each(coalesce(p_spec->'refs', '{}'::jsonb)) loop
    if r.key = 'values' then
      v_out := v_out || jsonb_build_object('values', coalesce((select jsonb_agg(k order by k) from (
        select public.configuration_row_key(r.target, p_workspace_id, x.value_id) as k from public.item_variant_values x
         where x.workspace_id = p_workspace_id and x.variant_id = (p_data->>'id')::uuid) y), '[]'::jsonb));
    else
      v_out := v_out || jsonb_build_object(r.key, case when p_data->>r.col is not null
        then public.configuration_row_key(r.target, p_workspace_id, (p_data->>r.col)::uuid) end);
    end if;
  end loop;
  if p_spec ? 'place' then
    v_out := v_out || jsonb_build_object('place', (select p.path from public.configuration_places(p_workspace_id) p
      where p.id = coalesce(p_data->>'level_id', p_data->>'office_id', p_data->>'desk_id', p_data->>'seat_id')::uuid));
  end if;
  -- a factor counts pieces of the unit the goods are kept in, so that unit goes with it
  if v_table = 'item_units' then
    v_out := v_out || jsonb_build_object('base', (select s.inventory_unit from public.services s where s.id = (p_data->>'item_id')::uuid));
  end if;
  return v_out;
end;
$function$
