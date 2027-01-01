-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A configuration from another country or in another currency arrives with what can be used here, and its preview says what
-- stays out.
--
--   * A package, a prepaid card, an accessory, a service or the subscription whose tax rate this business does not have
--     arrives without the rate and is named (`vat_rate`). Before, the whole configuration was refused with DKG11. What stands
--     here under the same name keeps the rate it has. A configuration that does not say its country is checked as before.
--   * A deployment says its country, so a package whose rate was switched off is deployed and taken back.
--   * Of several rates of one name and percentage the one in use arrives, whatever their order.
--   * The preview of a saved configuration and the record of what it changed leave out what the import leaves out, and the
--     preview names it (`refused`). A row that stays out does not hold back the part it belongs to.
--   * A saved configuration with rooms, parking places or charging stations is known whole by the inspection, so it can be
--     chosen for a new business.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- a function written again with each pair of p_changes (old, new) replaced once
create or replace function pg_temp.change_in(p_function regprocedure, p_changes text[]) returns void language plpgsql as $fn$
declare v_def text := pg_get_functiondef(p_function); i int;
begin
  for i in 1 .. array_length(p_changes, 1) loop
    v_def := pg_temp.anchor_replace(v_def, p_changes[i][1], p_changes[i][2]);
    if v_def is null then raise exception '% is not the function this was written for (change %)', p_function, i using errcode = 'P0001'; end if;
  end loop;
  execute v_def;
end;
$fn$;

-- ── a tax rate that can be used here ──
-- Whether the rate [p_label] of a configuration with the tables [p_tables] can be used in this business: the configuration
-- brings it in use, or it does not speak of it and the business has it in use, or [p_held], the rate of the same thing here,
-- is this very rate.
create or replace function public.configuration_vat_rate_usable(p_workspace_id uuid, p_tables jsonb, p_label text, p_held uuid default null)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(
      (select bool_or(coalesce((e.value->>'active')::boolean, true))
         from jsonb_array_elements(case when jsonb_typeof(p_tables->'vat_rates') = 'array' then p_tables->'vat_rates' else '[]'::jsonb end) e
        where e.value->>'label' = p_label),
      exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.label = p_label and r.active))
    or exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.id = p_held and r.label = p_label)
$$;
revoke execute on function public.configuration_vat_rate_usable(uuid, jsonb, text, uuid) from public, anon, authenticated;
comment on function public.configuration_vat_rate_usable(uuid, jsonb, text, uuid) is
  'Whether a tax rate a configuration names can be used in this business: it arrives in use, it is in use here, or the thing already holds it.';

-- [p_tables] and [p_ws] of a configuration without the references to tax rates this business cannot use, and what was named.
create or replace function public.configuration_rates_fence(p_workspace_id uuid, p_ws jsonb, p_tables jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_refused jsonb := '[]'::jsonb; v_table text; v_row jsonb; v_rows jsonb; v_held uuid;
begin
  -- rows that carry a key are looked at one by one where they are written
  foreach v_table in array array['packages', 'credit_products', 'accessories', 'services'] loop
    continue when coalesce(jsonb_typeof(p_tables->v_table), '') <> 'array' or public.configuration_rows_keyed(p_tables->v_table);
    v_rows := '[]'::jsonb;
    for v_row in select value from jsonb_array_elements(p_tables->v_table) loop
      if nullif(btrim(coalesce(v_row->>'vat_rate', '')), '') is not null then
        execute format('select t.vat_rate_id from public.%I t where t.workspace_id = $1 and t.name = $2 order by t.created_at limit 1', v_table)
          into v_held using p_workspace_id, v_row->>'name';
        if not public.configuration_vat_rate_usable(p_workspace_id, p_tables, v_row->>'vat_rate', v_held) then
          v_refused := v_refused || jsonb_build_object('entity', v_table, 'code', 'vat_rate', 'name', v_row->>'name', 'field', 'vat_rate',
            'reason', 'this business has no such tax rate');
          v_row := v_row - 'vat_rate';
        end if;
      end if;
      v_rows := v_rows || jsonb_build_array(v_row);
    end loop;
    p_tables := p_tables || jsonb_build_object(v_table, v_rows);
  end loop;
  if nullif(btrim(coalesce(p_ws->>'subscription_vat_rate', '')), '') is not null
     and not public.configuration_vat_rate_usable(p_workspace_id, p_tables, p_ws->>'subscription_vat_rate',
           (select w.subscription_vat_rate_id from public.workspaces w where w.id = p_workspace_id)) then
    v_refused := v_refused || jsonb_build_object('entity', 'vat', 'code', 'vat_rate', 'name', p_ws->>'subscription_vat_rate', 'field', 'subscription_vat_rate',
      'reason', 'this business has no such tax rate');
    p_ws := p_ws - 'subscription_vat_rate';
  end if;
  return jsonb_build_object('workspace', p_ws, 'tables', p_tables, 'refused', v_refused);
end;
$$;
revoke execute on function public.configuration_rates_fence(uuid, jsonb, jsonb) from public, anon, authenticated;
comment on function public.configuration_rates_fence(uuid, jsonb, jsonb) is
  'A configuration without the references to tax rates this business cannot use; the things arrive without them and are named.';

select pg_temp.change_in('public.configuration_source_fence(uuid, jsonb)', array[
  [$o$  v_here jsonb;
begin$o$, $n$  v_here jsonb;
  v_rates jsonb;
begin$n$],
  [$o$  -- a day on which another country is closed is none here$o$, $n$  -- a rate that was removed and added again stands twice: the one in use is the one that arrives
  if jsonb_typeof(v_t->'vat_rates') = 'array' then
    select coalesce(jsonb_agg(x.value order by x.ordinality), '[]'::jsonb) into v_rates from (
      select distinct on (e.value->>'label', (e.value->>'percent')::numeric) e.value, e.ordinality
        from jsonb_array_elements(v_t->'vat_rates') with ordinality e
       order by e.value->>'label', (e.value->>'percent')::numeric,
                (coalesce((e.value->>'active')::boolean, true) and coalesce(nullif(e.value->>'valid_to', '')::date >= public.workspace_today(p_workspace_id), true)) desc,
                e.ordinality desc) x;
    v_t := v_t || jsonb_build_object('vat_rates', v_rates);
  end if;
  -- what a tax rate was chosen for arrives without the rate where this business cannot use it
  if v_src_country is not null then
    v_rates := public.configuration_rates_fence(p_workspace_id, v_ws, v_t);
    v_ws := v_rates->'workspace'; v_t := v_rates->'tables'; v_refused := v_refused || (v_rates->'refused');
  end if;

  -- a day on which another country is closed is none here$n$]]);

-- ── the import keeps the rate of a row whose own did not arrive ──
-- a rate that was switched off twice: the one the thing holds
select pg_temp.change_in('public.import_vat_rate_id(uuid, text, uuid)', array[
  [$o$   order by r.active desc, r.created_at limit 1;$o$, $n$   order by r.active desc, r.id is not distinct from p_held desc, r.created_at limit 1;$n$]]);

select pg_temp.change_in('public.import_workspace_configuration(uuid, jsonb, text)', array[
  [$o$         and percent = (v_row->>'percent')::numeric
       order by created_at limit 1;$o$, $n$         and percent = (v_row->>'percent')::numeric
       order by active desc, created_at limit 1;$n$],
  [$o$price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)$o$,
   $n$price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end$n$],
  [$o$               stockable = stockable or (v_row->>'stock') is not null,
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)$o$,
   $n$               stockable = stockable or (v_row->>'stock') is not null,
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end$n$],
  [$o$               sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)$o$,
   $n$               sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end$n$],
  [$o$coalesce((v_row->>'active')::boolean, true), sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)$o$,
   $n$coalesce((v_row->>'active')::boolean, true), sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end$n$]]);

-- ── what a row lost on the way, in the same words before and after ──
-- What the row [p_name] of the part [p_entity] lost: [p_missing] of its decision [p_op]. What keeps an offer switched off is
-- named every time; any other missing reference once, when the row arrives.
create or replace function public.configuration_row_lost(p_workspace_id uuid, p_entity text, p_name text, p_currency text, p_op text, p_missing jsonb)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object('entity', p_entity,
      'code', case m when 'price' then 'currency' when 'no_price' then 'price' when 'vat_rate' then 'vat_rate' when 'purchase_vat_rate' then 'vat_rate' when 'rate' then 'country' else 'unlinked' end,
      'name', p_name, 'field', case m when 'no_price' then 'price' else m end,
      'reason', case m
        when 'price' then format('the configuration is priced in %s and this business in %s; give it a price here', p_currency,
          (select currency_code from public.workspaces where id = p_workspace_id))
        when 'no_price' then 'the configuration states no price; give it one here'
        when 'rate' then 'its tax rates are those of another country; state them here'
        when 'vat_rate' then 'this business has no such tax rate' when 'purchase_vat_rate' then 'this business has no such tax rate'
        else 'what it refers to did not arrive; choose it here' end) order by n), '[]'::jsonb)
    from jsonb_array_elements_text(p_missing) with ordinality x(m, n)
   where p_op <> 'clash' and (p_op in ('add', 'refuse') or m in ('price', 'no_price', 'activities', 'covers', 'service'))
$$;
revoke execute on function public.configuration_row_lost(uuid, text, text, text, text, jsonb) from public, anon, authenticated;
comment on function public.configuration_row_lost(uuid, text, text, text, text, jsonb) is
  'What a row of a configuration loses in this business, each with its code and reason: said by the preview and by the import.';

select pg_temp.change_in('public.configuration_lists_import(uuid, jsonb, text, boolean)', array[
  [$o$      for v_m in select jsonb_array_elements_text(v_d->'missing') loop
        -- what keeps an offer switched off is named every time; any other missing reference once, when the row arrives
        continue when v_d->>'op' = 'clash' or v_d->>'op' not in ('add', 'refuse') and v_m not in ('price', 'no_price', 'activities', 'covers', 'service');
        v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', case v_m when 'price' then 'currency' when 'no_price' then 'price' when 'vat_rate' then 'vat_rate' when 'purchase_vat_rate' then 'vat_rate' when 'rate' then 'country' else 'unlinked' end,
          'name', v_name, 'field', case v_m when 'no_price' then 'price' else v_m end, 'reason', case v_m when 'price' then format('the configuration is priced in %s and this business in %s; give it a price here', v_row->>'currency',
              (select currency_code from public.workspaces where id = p_workspace_id))
            when 'no_price' then 'the configuration states no price; give it one here'
            when 'rate' then 'its tax rates are those of another country; state them here'
            when 'vat_rate' then 'this business has no such tax rate' when 'purchase_vat_rate' then 'this business has no such tax rate' else 'what it refers to did not arrive; choose it here' end);
      end loop;$o$,
   $n$      v_out := v_out || public.configuration_row_lost(p_workspace_id, v_spec->>'entity', v_name, v_row->>'currency', v_d->>'op', v_d->'missing');$n$]]);

-- What the rows of [p_tables] would lose in this business, before anything is written. A row that stays as it is here or
-- stays out whole is no part of it: the comparison says that of the row itself. What comes along in the same configuration
-- is not missing.
create or replace function public.configuration_rows_lost(p_workspace_id uuid, p_tables jsonb, p_mode text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_out jsonb := '[]'::jsonb; v_spec jsonb; v_known jsonb; v_table text; v_row jsonb; v_d jsonb; v_missing jsonb; v_taken uuid[];
begin
  for v_spec in select value from jsonb_array_elements(public.configuration_row_spec()) loop
    v_table := v_spec->>'table';
    continue when not public.configuration_rows_keyed(p_tables->v_table);
    v_known := v_spec || jsonb_build_object(
      'refs', coalesce(v_spec->'refs', '{}'::jsonb) || case v_table
        when 'services' then '{"activity": ["service_categories"], "group": ["item_groups"]}'::jsonb
        when 'service_categories' then '{"rooms": ["session_rooms"]}'::jsonb
        when 'session_entitlement_products' then '{"activities": ["service_categories"], "service": ["services"]}'::jsonb
        else '{}'::jsonb end,
      'units', coalesce(v_spec->'units', '[]'::jsonb) || case v_table when 'services' then '["inventory_unit"]'::jsonb else '[]'::jsonb end);
    v_taken := public.configuration_rows_taken(p_workspace_id, v_table, p_tables->v_table);
    for v_row in select value from jsonb_array_elements(p_tables->v_table) loop
      v_d := public.configuration_row_decide(p_workspace_id, v_table, v_row, p_mode, v_taken);
      if v_d->>'id' is not null then v_taken := v_taken || (v_d->>'id')::uuid; end if;
      continue when v_d->>'op' in ('clash', 'refuse');
      -- a price nobody stated is something to do here, and the answer afterwards says it
      select coalesce(jsonb_agg(m), '[]'::jsonb) into v_missing from jsonb_array_elements_text(v_d->'missing') m
       where m <> 'no_price' and not case when m in ('vat_rate', 'purchase_vat_rate') then public.configuration_vat_rate_usable(p_workspace_id, p_tables, v_row->>m)
                      else public.configuration_row_promised(v_known || jsonb_build_object('must', jsonb_build_array(m)), v_row, jsonb_build_array(m), p_tables) end;
      v_out := v_out || public.configuration_row_lost(p_workspace_id, v_spec->>'entity',
        coalesce(v_row->>(v_spec->>'name'), public.configuration_row_title(p_workspace_id, v_spec, v_row, p_tables)), v_row->>'currency', v_d->>'op', v_missing);
    end loop;
  end loop;
  return v_out;
end;
$$;
revoke execute on function public.configuration_rows_lost(uuid, jsonb, text) from public, anon, authenticated;
comment on function public.configuration_rows_lost(uuid, jsonb, text) is
  'What the rows of a configuration would lose in this business, before anything is written.';

-- A charging station is paid by its accessory. In [p_plan] one whose accessory neither stands here nor arrives with
-- [p_tables] arrives switched off and without it, and is named: it would be given away. One that stands here already stays.
create or replace function public.configuration_plan_here(p_workspace_id uuid, p_plan jsonb, p_tables jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_plan jsonb := p_plan; v_lost jsonb := '[]'::jsonb; r record;
begin
  for r in select array[l.n - 1, o.n - 1, d.n - 1, s.n - 1]::text[] as at, l.v->>'name' as level, o.v->>'name' as office, d.v->>'name' as desk, s.v->>'name' as seat, s.v->'station' as station
             from jsonb_array_elements(case when jsonb_typeof(p_plan) = 'array' then p_plan else '[]'::jsonb end) with ordinality l(v, n),
                  jsonb_array_elements(coalesce(l.v->'offices', '[]'::jsonb)) with ordinality o(v, n),
                  jsonb_array_elements(coalesce(o.v->'desks', '[]'::jsonb)) with ordinality d(v, n),
                  jsonb_array_elements(coalesce(d.v->'seats', '[]'::jsonb)) with ordinality s(v, n)
            where coalesce(s.v#>>'{station,accessory}', '') <> ''
              and not exists (select 1 from public.accessories a where a.workspace_id = p_workspace_id and a.name = s.v#>>'{station,accessory}')
              and not exists (select 1 from jsonb_array_elements(coalesce(p_tables->'accessories', '[]'::jsonb)) a where a.value->>'name' = s.v#>>'{station,accessory}') loop
    if exists (select 1 from public.levels l join public.offices o on o.level_id = l.id join public.desks d on d.office_id = o.id
                 join public.seats s on s.desk_id = d.id join public.charging_stations c on c.seat_id = s.id
                where c.workspace_id = p_workspace_id and (l.name, o.name, d.name, s.name) = (r.level, r.office, r.desk, r.seat)) then
      v_plan := v_plan #- array[r.at[1], 'offices', r.at[2], 'desks', r.at[3], 'seats', r.at[4], 'station'];
    else
      v_plan := jsonb_set(v_plan, array[r.at[1], 'offices', r.at[2], 'desks', r.at[3], 'seats', r.at[4], 'station'], r.station || '{"accessory": null, "active": false}'::jsonb);
      v_lost := v_lost || jsonb_build_object('entity', 'floor_plan', 'code', 'unlinked', 'name', coalesce(nullif(r.seat, ''), r.station->>'name'), 'field', 'accessory',
        'reason', 'what it refers to did not arrive; choose it here');
    end if;
  end loop;
  return jsonb_build_object('plan', v_plan, 'lost', v_lost);
end;
$$;
revoke execute on function public.configuration_plan_here(uuid, jsonb, jsonb) from public, anon, authenticated;
comment on function public.configuration_plan_here(uuid, jsonb, jsonb) is
  'The plan of a configuration as this business can take it: a charging station whose accessory did not arrive comes switched off and is named.';

-- ── the saved configuration says whose money and whose country it is ──
select pg_temp.change_in('public.template_snapshot(public.workspace_templates, uuid)', array[
  [$o$    'workspace', coalesce(p_template.configuration->'workspace', '{}'::jsonb),$o$,
   $n$    -- the currency and the country it is right in: those of its owner, or of the region a built-in one states
    'workspace', coalesce(p_template.configuration->'workspace', '{}'::jsonb) || jsonb_strip_nulls(coalesce(
      (select jsonb_build_object('currency_code', o.currency_code, 'country_code', o.country_code)
         from public.workspaces o where o.id = p_template.owner_workspace_id),
      jsonb_build_object('currency_code', p_template.regional->>'currency_code', 'country_code', p_template.regional->>'country_code'))),$n$]]);

select pg_temp.change_in('public.apply_workspace_template(uuid, uuid, text[])', array[
  [$o$  v_plan_result jsonb := null;$o$, $n$  v_plan_result jsonb := null;
  v_plan jsonb;$n$],
  [$o$      jsonb_build_object('workspace', v_ws || coalesce(
        (select jsonb_build_object('currency_code', o.currency_code, 'country_code', o.country_code)
           from public.workspaces o where o.id = v_tpl.owner_workspace_id),
        -- one that belongs to nobody says in which region it is right
        case when v_tpl.owner_workspace_id is null then jsonb_strip_nulls(jsonb_build_object(
          'currency_code', v_tpl.regional->>'currency_code', 'country_code', v_tpl.regional->>'country_code')) end, '{}'::jsonb),$o$,
   $n$      jsonb_build_object('workspace', v_ws || (select coalesce(jsonb_object_agg(k.key, k.value), '{}'::jsonb)
           from jsonb_each(v_snapshot->'workspace') k where k.key in ('currency_code', 'country_code')),$n$],
  [$o$    v_plan_result := public.merge_floor_plan(p_workspace_id,
        public.template_priced_plan(v_tpl, p_workspace_id, v_snapshot->'tables'->'floor_plan'))$o$,
   $n$    v_plan := public.configuration_plan_here(p_workspace_id, v_snapshot->'tables'->'floor_plan', '{}'::jsonb);
    v_plan_result := public.merge_floor_plan(p_workspace_id,
        public.template_priced_plan(v_tpl, p_workspace_id, v_plan->'plan'))$n$],
  [$o$jsonb_build_object('refused', coalesce(v_imported->'refused', '[]'::jsonb)
      ||$o$, $n$jsonb_build_object('refused', coalesce(v_imported->'refused', '[]'::jsonb) || (v_plan->'lost')
      ||$n$]]);

-- ── the comparison leaves out what the import leaves out ──
select pg_temp.change_in('public.configuration_change_set(uuid, jsonb, text[], text)', array[
  [$o$  v_has_default boolean;
begin$o$, $n$  v_has_default boolean;
  v_fence jsonb;
  v_plan jsonb;
begin$n$],
  [$o$  v_dst := public.export_entities(p_to, p_entities);$o$, $n$  -- a rate of a part that is not taken does not come along
  v_fence := public.configuration_source_fence(p_to, case when 'vat' = any (p_entities) then p_snapshot else p_snapshot #- '{tables,vat_rates}' end);
  v_src_ws := coalesce(v_fence->'configuration'->'workspace', '{}'::jsonb);
  v_src_t := coalesce(v_fence->'configuration'->'tables', '{}'::jsonb);
  if p_mode = 'merge' and v_src_t ? 'floor_plan' then
    v_plan := public.configuration_plan_here(p_to, v_src_t->'floor_plan', v_src_t);
    v_src_t := v_src_t || jsonb_build_object('floor_plan', v_plan->'plan');
  end if;
  v_dst := public.export_entities(p_to, p_entities);$n$],
  [$o$      if p_mode = 'merge' and not v_src_ws ? v_k then continue; end if;$o$,
   $n$      if not v_src_ws ? v_k and (p_mode = 'merge' or p_snapshot->'workspace' ? v_k) then continue; end if;$n$],
  [$o$            if v_other <> v_row then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,$o$,
   $n$            -- a row that does not speak of its tax rate leaves the one that stands here
            if (v_other - case when v_row ? 'vat_rate' then '' else 'vat_rate' end) <> v_row then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,$n$],
  [$o$  return jsonb_build_object('mode', p_mode, 'entities', v_out);$o$,
   $n$  return jsonb_build_object('mode', p_mode, 'entities', v_out, 'refused', (
    select coalesce(jsonb_agg(r.value order by r.ordinality), '[]'::jsonb) from jsonb_array_elements(v_fence->'refused') with ordinality r
     where r.value->>'entity' = any (p_entities)),
    'lost', public.configuration_rows_lost(p_to, (select coalesce(jsonb_object_agg(t.key, t.value), '{}'::jsonb) from jsonb_each(v_src_t) t
      where t.key = 'vat_rates' or exists (select 1 from jsonb_array_elements(public.deployable_entities()) e
        where e.value->>'key' = any (p_entities) and e.value->'tables' ? t.key)), p_mode)
      || case when 'floor_plan' = any (p_entities) then coalesce(v_plan->'lost', '[]'::jsonb) else '[]'::jsonb end);$n$]]);

-- a row that stays out is told, and holds nothing back: the part is judged by what would arrive
select pg_temp.change_in('public.configuration_group_states(jsonb)', array[
  [$o$  v_items jsonb;
  v_state text;$o$, $n$  v_items jsonb;
  v_arriving jsonb;
  v_state text;$n$],
  [$o$    v_reason := null;
    if jsonb_array_length(v_items) = 0 then$o$, $n$    v_reason := null;
    select coalesce(jsonb_agg(x.value), '[]'::jsonb) into v_arriving
      from jsonb_array_elements(v_items) x where coalesce(x.value->>'reason', '') not in ('currency', 'unlinked');
    if jsonb_array_length(v_arriving) = 0 then$n$],
  [$o$    elsif exists (select 1 from jsonb_array_elements(v_items) x where coalesce((x.value->>'attention')::boolean, false)) then$o$,
   $n$    elsif exists (select 1 from jsonb_array_elements(v_arriving) x where coalesce((x.value->>'attention')::boolean, false)) then$n$],
  [$o$        from jsonb_array_elements(v_items) x where coalesce((x.value->>'attention')::boolean, false);$o$,
   $n$        from jsonb_array_elements(v_arriving) x where coalesce((x.value->>'attention')::boolean, false);$n$],
  [$o$    elsif not exists (select 1 from jsonb_array_elements(v_items) x where x.value->>'op' <> 'add') then$o$,
   $n$    elsif not exists (select 1 from jsonb_array_elements(v_arriving) x where x.value->>'op' <> 'add') then$n$]]);

select pg_temp.change_in('public.preview_workspace_template(uuid, uuid, text[])', array[
  [$o$  v_snapshot jsonb;
begin$o$, $n$  v_snapshot jsonb;
  v_set jsonb;
begin$n$],
  [$o$  return v_head || jsonb_build_object('refused', case when v_compat->'selected' ? 'closure_days' then v_snapshot->'refused' else '[]'::jsonb end,$o$,
   $n$  v_set := public.configuration_change_set(p_workspace_id, v_snapshot, array(select jsonb_array_elements_text(v_compat->'selected')), 'merge');
  -- what the answer after it will name, each with the part it belongs to
  return v_head || jsonb_build_object('refused', (select coalesce(jsonb_agg(r.value || jsonb_build_object('group', e.value->'group') order by r.ordinality), '[]'::jsonb)
      from jsonb_array_elements(case when v_compat->'selected' ? 'closure_days' then v_snapshot->'refused' else '[]'::jsonb end || (v_set->'refused') || (v_set->'lost')) with ordinality r
      left join jsonb_array_elements(public.deployable_entities()) e on e.value->>'key' = r.value->>'entity'),$n$],
  [$o$    public.configuration_change_set(p_workspace_id, v_snapshot,
      array(select jsonb_array_elements_text(v_compat->'selected')), 'merge'))));$o$, $n$    v_set)));$n$]]);

-- ── a deployment ──
-- What a deployment takes from a business, or keeps of it for the way back: its parts, and the country they are right in.
create or replace function public.deployment_state(p_workspace_id uuid, p_entities text[])
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_set(s.state, '{workspace}', (s.state->'workspace') || (select jsonb_build_object('country_code', w.country_code) from public.workspaces w where w.id = p_workspace_id))
    from (select public.export_entities(p_workspace_id, p_entities) as state) s
$$;
revoke execute on function public.deployment_state(uuid, text[]) from public, anon, authenticated;
comment on function public.deployment_state(uuid, text[]) is
  'The parts of a business a deployment carries or keeps for the way back, with the country they are right in.';
select pg_temp.change_in('public.deploy_entities(uuid, uuid, text[])', array[
  [$o$  v_before := public.export_entities(p_to, p_entities);
  v_snapshot := public.export_entities(p_from, p_entities);$o$,
   $n$  v_before := public.deployment_state(p_to, p_entities);
  v_snapshot := public.deployment_state(p_from, p_entities);$n$]]);
select pg_temp.change_in('public.preview_deployment(uuid, uuid, text[])', array[
  [$o$public.configuration_change_set(p_to, public.export_entities(p_from, p_entities), p_entities, 'mirror')$o$,
   $n$public.configuration_change_set(p_to, public.deployment_state(p_from, p_entities), p_entities, 'mirror')$n$]]);

-- ── the fields of a place ──
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('floor_plan[].offices[].area_kind', '{"entity":"floor_plan","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].capacity', '{"entity":"floor_plan","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].parking_kind', '{"entity":"floor_plan","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].resource_kind', '{"entity":"floor_plan","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].slot_minutes', '{"entity":"floor_plan","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station', '{"entity":"floor_plan","type":"map","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station.accessory', '{"entity":"floor_plan","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["accessories.name"],"process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station.active', '{"entity":"floor_plan","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station.connector', '{"entity":"floor_plan","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station.name', '{"entity":"floor_plan","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('floor_plan[].offices[].desks[].seats[].station.power_kw', '{"entity":"floor_plan","type":"decimal","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1587);
