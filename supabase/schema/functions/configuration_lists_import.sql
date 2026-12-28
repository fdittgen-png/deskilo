-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_lists_import(p_workspace_id uuid, p_tables jsonb, p_mode text, p_late boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb; v_spec jsonb; v_table text; v_row jsonb; v_d jsonb; v_id uuid; v_name text; v_m text; v_seen uuid[]; v_taken uuid[];
  v_queue jsonb; v_first int; v_at int;
begin
  for v_spec in select value from jsonb_array_elements(public.configuration_row_spec())
      where coalesce((value->>'late')::boolean, false) = p_late loop
    v_table := v_spec->>'table'; v_seen := '{}';
    if not public.configuration_rows_keyed(p_tables->v_table) then
      if v_table <> 'services' and jsonb_typeof(p_tables->v_table) = 'array' and jsonb_array_length(p_tables->v_table) > 0 then
        perform public.refuse('DKG11', jsonb_build_object('field', v_table, 'reason', 'row_key'), 'a row of the configuration has no key');
      end if;
      continue;
    end if;
    if v_table = 'session_rooms' and jsonb_array_length(p_tables->v_table) > 0 and not public.feature_effective(p_workspace_id, 'sessions') then
      v_out := v_out || jsonb_build_object('entity', 'class_rooms', 'code', 'feature', 'reason', 'this business does not offer sessions, so it takes no rooms for classes');
      continue;
    end if;
    v_taken := public.configuration_rows_taken(p_workspace_id, v_table, p_tables->v_table);
    -- the bands of a price must not overlap: what the other side no longer has makes room first
    if p_mode = 'mirror' and v_table = 'price_rule_lines' then
      update public.price_rule_lines l set active = false, revision = l.revision + 1
       where l.workspace_id = p_workspace_id and l.active and l.practitioner_id is null and l.id <> all (array(
         select (public.configuration_row_decide(p_workspace_id, v_table, e.value, p_mode, v_taken)->>'id')::uuid from jsonb_array_elements(p_tables->v_table) e
          where public.configuration_row_decide(p_workspace_id, v_table, e.value, p_mode, v_taken)->>'id' is not null))
         and not exists (select 1 from jsonb_array_elements(p_tables->v_table) e
                          where public.configuration_row_here(p_workspace_id, v_table, e.value)->'missing' ? 'price');
    end if;
    v_queue := p_tables->v_table; v_first := jsonb_array_length(v_queue); v_at := 0;
    while v_at < jsonb_array_length(v_queue) loop
      v_row := v_queue->v_at; v_at := v_at + 1;
      v_d := public.configuration_row_decide(p_workspace_id, v_table, v_row, p_mode, v_taken);
      v_name := coalesce(v_row->>(v_spec->>'name'), public.configuration_row_title(p_workspace_id, v_spec, v_row, p_tables)); v_id := (v_d->>'id')::uuid;
      if v_d->>'op' in ('add', 'change') then
        begin
          v_id := public.configuration_row_write(p_workspace_id, v_table, v_id, v_d->'set', v_row || jsonb_build_object('mode', p_mode));
        exception when sqlstate 'DKK42' then
          -- a band that is in the way may move when its own row is written: once more at the end, then it is a clash
          if v_at <= v_first then v_queue := v_queue || jsonb_build_array(v_row); continue; end if;
          v_id := null;
          v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', 'clash', 'name', v_name, 'reason', 'this business has its own prices for these units, and they stay as they are');
        end;
      elsif v_d->>'op' = 'clash' then
        v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', 'clash', 'name', v_name, 'reason', 'this business has its own row of this name, and it stays as it is');
      end if;
      if v_id is not null then
        v_seen := v_seen || v_id; v_taken := v_taken || v_id;
        insert into public.configuration_row_origins (workspace_id, row_table, row_key, row_id, brought, applied)
        values (p_workspace_id, v_table, v_row->>'row_key', v_id, (v_d->>'brought')::boolean, v_d->'applied')
        on conflict (workspace_id, row_table, row_key) do update set row_id = excluded.row_id, brought = excluded.brought, applied = excluded.applied
         where (configuration_row_origins.row_id, configuration_row_origins.brought, configuration_row_origins.applied)
               is distinct from (excluded.row_id, excluded.brought, excluded.applied);
      end if;
      for v_m in select jsonb_array_elements_text(v_d->'kept') loop
        v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', 'changed_here', 'name', v_name, 'field', v_m, 'reason', 'it was changed here and in the configuration; what stands here stays');
      end loop;
      for v_m in select jsonb_array_elements_text(v_d->'missing') loop
        -- what keeps an offer switched off is named every time; any other missing reference once, when the row arrives
        continue when v_d->>'op' = 'clash' or v_d->>'op' not in ('add', 'refuse') and v_m not in ('price', 'no_price', 'activities', 'covers', 'service');
        v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', case v_m when 'price' then 'currency' when 'no_price' then 'price' when 'vat_rate' then 'vat_rate' when 'purchase_vat_rate' then 'vat_rate' when 'rate' then 'country' else 'unlinked' end,
          'name', v_name, 'field', case v_m when 'no_price' then 'price' else v_m end, 'reason', case v_m when 'price' then format('the configuration is priced in %s and this business in %s; give it a price here', v_row->>'currency',
              (select currency_code from public.workspaces where id = p_workspace_id))
            when 'no_price' then 'the configuration states no price; give it one here'
            when 'rate' then 'its tax rates are those of another country; state them here'
            when 'vat_rate' then 'this business has no such tax rate' when 'purchase_vat_rate' then 'this business has no such tax rate' else 'what it refers to did not arrive; choose it here' end);
      end loop;
    end loop;
    -- a source priced in another currency says nothing about which offers of this business still stand
    if p_mode = 'mirror' and v_table in ('services', 'session_entitlement_products', 'guest_pass_offers', 'charge_codes')
       and not exists (select 1 from jsonb_array_elements(p_tables->v_table) e
                        where public.configuration_row_here(p_workspace_id, v_table, e.value)->'missing' ? 'price') then
      execute format('update public.%I t set active = false where t.workspace_id = $1 and t.active and t.id <> all ($2)%s', v_table,
        case v_table when 'session_entitlement_products' then ' and t.legacy is null' else '' end) using p_workspace_id, v_seen;
    end if;
  end loop;
  return v_out;
end;
$function$
