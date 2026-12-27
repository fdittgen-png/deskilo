-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_decide(p_workspace_id uuid, p_table text, p_row jsonb, p_mode text, p_taken uuid[] DEFAULT '{}'::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_spec jsonb; v_here jsonb; v_in jsonb; v_id uuid; v_named uuid; v_origin public.configuration_row_origins;
  v_local jsonb; v_set jsonb := '{}'::jsonb; v_kept text[] := '{}'; v_f text; v_equal boolean; v_brought boolean := true;
  v_sql text; v_missing jsonb; v_unpriced boolean; v_unbound boolean; v_known jsonb; v_keyed boolean;
begin
  select e.value into v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  v_here := public.configuration_row_here(p_workspace_id, p_table, p_row);
  v_missing := v_here->'missing';
  if v_spec ? 'must' and v_missing ?| array(select jsonb_array_elements_text(v_spec->'must')) then
    return jsonb_build_object('op', 'refuse', 'id', null, 'brought', false, 'set', '{}'::jsonb, 'applied', '{}'::jsonb, 'missing', v_missing, 'kept', '[]'::jsonb);
  end if;
  -- an offer without its price would be given away, and a pass that lost a restriction would cover more than it was
  -- sold for: neither is ever switched on by a configuration
  v_unpriced := v_spec ? 'price' and v_missing ?| array['price', 'no_price'];
  v_unbound := p_table = 'session_entitlement_products' and v_missing ?| array['activities', 'covers', 'service'];
  v_in := (v_here->'row') - 'code' - 'built_in';
  if v_spec->'columns' ? 'code' then v_in := v_here->'row'; end if;
  v_id := public.configuration_row_find(p_workspace_id, p_table, p_row->>'row_key');
  v_keyed := v_id is not null;
  select * into v_origin from public.configuration_row_origins o
   where o.workspace_id = p_workspace_id and o.row_table = p_table and o.row_key = p_row->>'row_key';
  -- an activity every business is given is the same one everywhere
  if v_id is null and p_table = 'service_categories' and coalesce((p_row->>'built_in')::boolean, false) then
    select c.id into v_id from public.service_categories c
     where c.workspace_id = p_workspace_id and c.built_in and c.code = p_row->>'code';
    if v_id is not null and p_mode = 'merge' and exists (select 1 from public.service_categories c where c.id = v_id
         and (c.label <> '' or c.words <> '{}'::jsonb or num_nonnulls(c.session_opens_days, c.session_closes_minutes, c.session_cancel_hours,
              c.session_late_cost, c.session_no_show_cost, c.session_min_participants, c.session_max_places, c.session_waiting_list,
              c.session_promote_until_minutes) > 0 or exists (select 1 from public.service_category_rooms r where r.category_id = c.id))) then
      v_brought := false;
    end if;
  end if;
  -- the goods here are counted in their unit, and what was counted stays true
  if p_table = 'services' and v_id is not null then v_in := v_in - 'inventory_unit'; end if;
  if v_id is null and v_spec ? 'list' then
    v_known := public.configuration_list_known(p_workspace_id, v_spec, p_row, v_here->'row', p_taken);
    v_id := (v_known->>'id')::uuid;
    if v_id is not null and (v_known->>'given')::boolean then v_brought := p_mode = 'mirror' or not (v_known->>'own')::boolean;
    elsif v_id is not null then v_named := v_id; v_brought := p_mode = 'mirror';
    elsif p_table = 'price_rule_lines' and p_mode = 'merge' and coalesce((v_in->>'active')::boolean, true)
          and public.configuration_band_taken(p_workspace_id, v_spec, v_here->'row', p_taken) then
      return jsonb_build_object('op', 'clash', 'id', null, 'brought', false, 'set', '{}'::jsonb, 'applied', '{}'::jsonb, 'missing', v_missing, 'kept', '[]'::jsonb);
    end if;
  end if;
  if v_id is null and btrim(coalesce(p_row->>(v_spec->>'name'), '')) <> '' then
    v_sql := format('select t.id from public.%I t where t.workspace_id = $1 and lower(btrim(t.%I)) = lower(btrim($2)) %s order by t.id = any ($3), t.created_datetime, t.id limit 1',
      p_table, v_spec->>'name', case v_spec->>'gone' when 'retired_at' then 'and t.retired_at is null' else '' end);
    execute v_sql into v_named using p_workspace_id, p_row->>(v_spec->>'name'), p_taken;
    v_id := v_named;
    -- a deployment makes the other side equal, so the name is enough there; anywhere else a row of the business is its own
    v_brought := p_mode = 'mirror';
  end if;
  if not v_keyed and v_id = any (p_taken) then
    -- a room, an activity and a unit have a name nobody else has, so the second of a name cannot arrive
    if v_spec ? 'gone' then
      return jsonb_build_object('op', 'clash', 'id', null, 'brought', false, 'set', '{}'::jsonb, 'applied', '{}'::jsonb,
        'missing', v_missing, 'kept', '[]'::jsonb, 'local', public.configuration_row_local(p_workspace_id, p_table, v_id));
    end if;
    v_id := null;
  end if;
  if v_id is null then
    if v_unpriced then v_set := jsonb_build_object('active', false, v_spec->>'price', 0); end if;
    if v_unbound then v_set := v_set || '{"active": false}'::jsonb; end if;
    return jsonb_build_object('op', 'add', 'id', null, 'brought', true, 'set', v_in || v_set, 'applied', v_in, 'missing', v_here->'missing', 'kept', '[]'::jsonb);
  end if;
  if v_origin.row_id = v_id and p_mode = 'merge' then v_brought := v_origin.brought; end if;
  v_local := public.configuration_row_local(p_workspace_id, p_table, v_id);
  select coalesce(bool_and(v_local->k is not distinct from v), true) into v_equal from jsonb_each(v_in) e(k, v);
  if not v_brought then
    return jsonb_build_object('op', case when v_equal then 'same' else 'clash' end, 'brought', false,
      -- an equal row and a given activity are referred to; a row that only shares the name is not
      'id', case when v_equal or v_named is null then v_id end,
      'set', '{}'::jsonb, 'applied', '{}'::jsonb, 'missing', v_here->'missing', 'kept', '[]'::jsonb, 'local', v_local);
  end if;
  for v_f in select k from jsonb_object_keys(v_in) k order by k loop
    continue when v_local->v_f is not distinct from v_in->v_f;
    continue when v_unbound and v_missing ? v_f;
    continue when v_f = 'active' and v_in->>v_f = 'true' and (v_unbound or v_unpriced and coalesce((v_local->>(v_spec->>'price'))::bigint, 0) = 0);
    if p_mode = 'mirror' or v_origin.row_id is null or not v_origin.applied ? v_f or v_origin.applied->v_f = v_local->v_f then
      -- two rows that say the same would be one row twice
      if v_spec->'match' ? v_f and public.configuration_list_match(p_workspace_id, v_spec, v_local || jsonb_build_object(v_f, v_in->v_f), '{}', v_id) is not null then
        v_kept := v_kept || v_f; continue;
      end if;
      if v_f = v_spec->>'name' and (p_mode = 'merge' or v_spec ? 'gone') then
        execute format('select t.id from public.%I t where t.workspace_id = $1 and t.id <> $3 and lower(btrim(t.%I)) = lower(btrim($2)) %s limit 1', p_table, v_f,
          case v_spec->>'gone' when 'retired_at' then 'and t.retired_at is null' else '' end) into v_named using p_workspace_id, v_in->>v_f, v_id;
        if v_named is not null then v_kept := v_kept || v_f; continue; end if;
      end if;
      v_set := v_set || jsonb_build_object(v_f, v_in->v_f);
    elsif v_origin.applied->v_f is distinct from v_in->v_f then
      v_kept := v_kept || v_f;
    end if;
  end loop;
  return jsonb_build_object('op', case when v_set = '{}'::jsonb then 'same' else 'change' end, 'id', v_id, 'brought', true, 'set', v_set,
    'applied', coalesce(v_origin.applied, '{}'::jsonb) || v_in, 'missing', v_here->'missing', 'kept', to_jsonb(v_kept), 'local', v_local);
end;
$function$
