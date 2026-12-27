-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_write(p_workspace_id uuid, p_table text, p_id uuid, p_set jsonb, p_row jsonb, p_missing jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := p_id; v_cols text[]; v_set jsonb := p_set; v_code text;
begin
  if p_table = 'services' then
    if v_set ? 'vat_rate' then
      v_set := v_set || jsonb_build_object('vat_rate_id', public.import_vat_rate_id(p_workspace_id, v_set->>'vat_rate'));
    end if;
    if v_set ? 'activity' then
      v_set := v_set || jsonb_build_object('category_id', public.configuration_row_find(p_workspace_id, 'service_categories', v_set->>'activity'));
    end if;
  elsif p_table = 'session_entitlement_products' then
    if v_set ? 'activities' then
      v_set := v_set || jsonb_build_object('category_ids', coalesce((select jsonb_agg(public.configuration_row_find(p_workspace_id, 'service_categories', k))
        from jsonb_array_elements_text(v_set->'activities') k), '[]'::jsonb));
    end if;
    if v_set ? 'service' then
      v_set := v_set || jsonb_build_object('catalogue_item_id', public.configuration_row_find(p_workspace_id, 'services', v_set->>'service'));
    end if;
  end if;
  if p_id is null then
    -- without its price nothing is sold: it waits, switched off, until somebody gives it one
    if p_table in ('services', 'session_entitlement_products') and p_missing ? 'price' then
      v_set := v_set || jsonb_build_object('active', false, case p_table when 'services' then 'price_cents' else 'price_minor' end, 0);
    end if;
    if p_table = 'session_entitlement_products' then
      v_set := v_set || jsonb_build_object('currency', (select currency_code from public.workspaces where id = p_workspace_id));
      -- a pass that lost a restriction would cover more than it was sold for
      if p_missing ?| array['activities', 'covers', 'service'] then v_set := v_set || '{"active": false}'::jsonb; end if;
    elsif p_table = 'service_categories' then
      v_code := p_row->>'code';
      if coalesce(v_code, '') !~ '^[a-z][a-z0-9_]{0,39}$' or exists (select 1 from public.service_categories c where c.workspace_id = p_workspace_id and c.code = v_code) then
        v_code := 'c_' || left(p_row->>'row_key', 20);
      end if;
      v_set := v_set || jsonb_build_object('code', v_code);
    end if;
  end if;
  select array_agg(c) into v_cols from (
    select c from jsonb_array_elements(public.configuration_row_spec()) e, jsonb_array_elements_text(e.value->'columns') c
     where e.value->>'table' = p_table
    union select unnest(array['vat_rate_id', 'category_id', 'category_ids', 'catalogue_item_id'])
    union select unnest(case when p_id is null then array['currency', 'code'] else '{}'::text[] end)) x
   where v_set ? c and v_set->c <> 'null'::jsonb or (v_set ? c and p_id is not null);
  if p_id is null then
    execute format('insert into public.%1$I (workspace_id, %2$s) select $1, %3$s from jsonb_populate_record(null::public.%1$I, $2) v returning id', p_table,
      (select string_agg(quote_ident(c), ', ' order by c) from unnest(v_cols) c), (select string_agg('v.' || quote_ident(c), ', ' order by c) from unnest(v_cols) c))
      into v_id using p_workspace_id, v_set;
  elsif cardinality(v_cols) > 0 then
    execute format('update public.%1$I t set %2$s from jsonb_populate_record(null::public.%1$I, $2) v where t.workspace_id = $1 and t.id = $3', p_table,
      (select string_agg(format('%1$I = v.%1$I', c), ', ' order by c) from unnest(v_cols) c)
      || case when p_table = 'session_entitlement_products' then ', revision = t.revision + 1' else '' end) using p_workspace_id, v_set, p_id;
  end if;
  if p_table = 'service_categories' and v_set ? 'rooms' then
    delete from public.service_category_rooms r where r.workspace_id = p_workspace_id and r.category_id = v_id
      and not v_set->'rooms' ? public.configuration_row_key('session_rooms', p_workspace_id, r.room_id);
    insert into public.service_category_rooms (workspace_id, category_id, room_id)
    select p_workspace_id, v_id, public.configuration_row_find(p_workspace_id, 'session_rooms', k) from jsonb_array_elements_text(v_set->'rooms') k
    on conflict do nothing;
  end if;
  return v_id;
end;
$function$
