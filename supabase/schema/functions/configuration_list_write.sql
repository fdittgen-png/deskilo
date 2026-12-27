-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_write(p_workspace_id uuid, p_spec jsonb, p_id uuid, p_set jsonb, p_row jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_table text := p_spec->>'table'; v_id uuid := p_id; v_set jsonb := p_set; v_cols text[]; v_code text := p_row->>'code'; v_flag text; v_busy boolean;
begin
  -- a conversion is written whole: its two factors mean nothing without its direction
  if v_table = 'unit_conversions' then v_set := coalesce(public.configuration_row_local(p_workspace_id, v_table, p_id), '{}'::jsonb) || v_set; end if;
  v_set := public.configuration_list_columns(p_workspace_id, p_spec, v_set);
  if p_id is null then
    if v_table = 'unit_conversions' then v_set := v_set || '{"authored": true}'::jsonb;
    elsif v_table = 'price_rule_lines' then v_set := v_set || jsonb_build_object('currency', (select upper(currency_code) from public.workspaces where id = p_workspace_id));
    elsif p_spec ? 'coded' then
      execute format('select exists (select 1 from public.%I t where t.workspace_id = $1 and t.code = $2)', v_table) into v_busy using p_workspace_id, v_code;
      if v_busy or coalesce(v_code, '') !~ '^[a-z][a-z0-9_]{0,39}$' then v_code := 'c_' || left(p_row->>'row_key', 20); end if;
      -- the given terms are made when they are first used, so one of them may not be here yet
      v_busy := v_table = 'payment_term_profiles' and coalesce((p_row->>'built_in')::boolean, false) and v_code ~ '^net_[0-9]{1,3}$';
      v_set := v_set || jsonb_build_object('code', v_code, 'built_in', v_busy);
      if not v_busy and btrim(coalesce(v_set->>'label', '')) = '' then v_set := v_set || jsonb_build_object('label', v_code); end if;
    end if;
  end if;
  -- one default only: a deployment moves it, a configuration leaves the one the business chose
  foreach v_flag in array case v_table when 'payment_term_profiles' then array['is_default'] when 'item_units' then array['default_purchase', 'default_sale'] else '{}'::text[] end loop
    continue when coalesce((v_set->>v_flag)::boolean, false) is not true;
    execute format('select exists (select 1 from public.%1$I t where t.workspace_id = $1 and t.id is distinct from $2 and %3$s and %2$s
        and not exists (select 1 from public.configuration_row_origins o where o.workspace_id = $1 and o.row_table = %1$L and o.row_id = t.id and o.brought))', v_table,
      case v_table when 'item_units' then format('t.%I', v_flag) else 'not t.built_in' end, case v_table when 'item_units' then 't.item_id = $3' else 'true' end)
      into v_busy using p_workspace_id, p_id, public.configuration_row_find(p_workspace_id, 'services', p_row->>'item');
    if v_busy and p_row->>'mode' = 'merge' then v_set := v_set - v_flag;
    else
      execute format('update public.%1$I t set %2$I = false where t.workspace_id = $1 and t.%2$I and t.id is distinct from $2 and %3$s', v_table, v_flag,
        case v_table when 'item_units' then 't.item_id = $3' else 'true' end) using p_workspace_id, p_id, public.configuration_row_find(p_workspace_id, 'services', p_row->>'item');
    end if;
  end loop;
  select array_agg(k) into v_cols from jsonb_object_keys(v_set) k where p_id is not null or v_set->k <> 'null'::jsonb;
  if p_id is null then
    execute format('insert into public.%1$I (workspace_id, %2$s) select $1, %3$s from jsonb_populate_record(null::public.%1$I, $2) v returning id', v_table,
      (select string_agg(quote_ident(c), ', ' order by c) from unnest(v_cols) c), (select string_agg('v.' || quote_ident(c), ', ' order by c) from unnest(v_cols) c))
      into v_id using p_workspace_id, v_set;
  elsif cardinality(v_cols) > 0 then
    execute format('update public.%1$I t set %2$s from jsonb_populate_record(null::public.%1$I, $2) v where t.workspace_id = $1 and t.id = $3', v_table,
      (select string_agg(format('%1$I = v.%1$I', c), ', ' order by c) from unnest(v_cols) c) || case when p_spec ? 'rev' then ', revision = t.revision + 1' else '' end)
      using p_workspace_id, v_set, p_id;
  end if;
  if v_table = 'item_variants' and v_set ? 'canonical' then
    delete from public.item_variant_values x where x.workspace_id = p_workspace_id and x.variant_id = v_id;
    insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id)
    select p_workspace_id, v_id, x.dimension_id, x.id from public.item_dimension_values x where x.workspace_id = p_workspace_id
       and x.id in (select public.configuration_row_find(p_workspace_id, 'item_dimension_values', k) from jsonb_array_elements_text(p_set->'values') k);
  end if;
  return v_id;
end;
$function$
