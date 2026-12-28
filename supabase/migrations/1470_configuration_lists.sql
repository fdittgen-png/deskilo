-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The lists a business sets up travel with its configuration as well: units of an article and variants, groups of goods
-- and of customers, categories, terms, charge codes, guest passes and the prices of places. They go through the list and
-- the functions of 1463. A place is named by its path, and what names one is written after the plan. A deployment says
-- what stayed out, and a file can be looked at before it is taken in.

-- ── the list ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The tables whose rows travel by key, in the order they are written: a row refers only to rows of a table before it.
-- list: written by the functions of a list below. match: the fields that make two rows the same one where no name does.
-- must: without it the row stays out. money and rates: only in the same currency and country. refs: field, the table it
-- names and the column that holds it. late: names a place of the plan, so it is written after the plan.
-- restates 1463: 39 of 62 lines change
create or replace function public.configuration_row_spec()
returns jsonb language sql immutable set search_path to 'public' as $function$
  select $json$[
    {"table":"workspace_units","entity":"units","name":"code","gone":"archived",
     "columns":["code","label","dimension","factor_num","factor_den","un_ece_code","sort_order"]},
    {"table":"unit_conversions","entity":"units","list":true,"gone":"never","match":["from_unit","to_unit"],"must":["from_unit","to_unit"],
     "columns":["from_unit","to_unit","factor_num","factor_den"],"units":["from_unit","to_unit"]},
    {"table":"session_rooms","entity":"class_rooms","name":"name","gone":"retired_at",
     "columns":["name","kind","capacity","reserve_own_work","reserve_from_minute","reserve_until_minute",
       "reserve_ahead_days","reserve_notice_minutes","reserve_min_minutes","reserve_max_minutes","reserve_cancel_hours",
       "reserve_approval"]},
    {"table":"service_categories","entity":"activities","name":"label","gone":"retired_at",
     "columns":["label","sort_order","variant","words","session_opens_days","session_closes_minutes",
       "session_cancel_hours","session_late_cost","session_no_show_cost","session_min_participants","session_max_places",
       "session_waiting_list","session_promote_until_minutes"]},
    {"table":"item_groups","entity":"item_groups","list":true,"rev":true,"gone":"never","match":["parent","name"],
     "columns":["name","tracking","shelf_life_days","tag_mode","inventory_unit","default_purchase_unit","default_purchase_factor_num",
       "default_purchase_factor_den","default_receive_unit","default_receive_factor_num","default_receive_factor_den","default_sale_unit",
       "default_sale_factor_num","default_sale_factor_den","default_sale_price_cents","supply_class","price_rounding","target_margin_bps",
       "reorder_point_default","reorder_quantity_default","count_every_days","min_age","sold_by_weight","weight_basis"],
     "units":["inventory_unit"],"money":["default_sale_price_cents"],"refs":{"parent":["item_groups","parent_id"]},
     "vat":{"vat_rate":"vat_rate_id","purchase_vat_rate":"default_purchase_vat_rate_id"}},
    {"table":"services","entity":"services","name":"name","price":"price_cents",
     "columns":["name","price_cents","active","stock","stockable","supply_class","description","duration_minutes",
       "sort_order","purchasable","sellable","inventory_unit","min_age","offered_as","usual_capacity","level","room_kind","delivery",
       "session_opens_days","session_closes_minutes","session_cancel_hours","session_late_cost","session_no_show_cost",
       "session_min_participants","session_max_places","session_waiting_list","session_promote_until_minutes",
       "session_buffer_before_minutes","session_buffer_after_minutes","session_step_minutes","session_deposit_percent",
       "session_join","offer_unit","offer_resource","offer_party_size","offer_eligibility","offer_fees_cents"]},
    {"table":"item_units","entity":"services","list":true,"gone":"never","match":["item","unit"],"must":["item","unit"],
     "columns":["unit","factor_num","factor_den","default_purchase","default_sale","price_cents"],
     "money":["price_cents"],"refs":{"item":["services","item_id"]}},
    {"table":"item_dimensions","entity":"item_variants","list":true,"rev":true,"gone":"never","match":["name"],"columns":["name","active"]},
    {"table":"item_dimension_values","entity":"item_variants","list":true,"gone":"never","match":["dimension","label"],"must":["dimension"],
     "columns":["label","active"],"refs":{"dimension":["item_dimensions","dimension_id"]}},
    {"table":"item_variants","entity":"item_variants","list":true,"gone":"never","match":["item","values"],"must":["item","values"],
     "columns":["price_cents","active"],"money":["price_cents"],
     "refs":{"item":["services","item_id"],"values":["item_dimension_values","canonical"]}},
    {"table":"session_entitlement_products","entity":"passes","name":"name","price":"price_minor",
     "columns":["name","kind","sessions","quota_period","quota","validity_days","price_minor","active","unit",
       "covers","validity_rule","validity_months","quota_basis","share_pct","fee_rule"]},
    {"table":"expense_categories","entity":"expense_categories","list":true,"coded":true,"name":"label","gone":"retired_at",
     "columns":["label","sort_order","vat_rate_percent","deductible_percent"],"rates":["vat_rate_percent","deductible_percent"]},
    {"table":"customer_groups","entity":"customer_groups","list":true,"rev":true,"name":"code","gone":"archived_at","columns":["code","name"]},
    {"table":"payment_term_profiles","entity":"payment_terms","list":true,"coded":true,"name":"label","gone":"retired_at",
     "columns":["label","sort_order","is_default","due_days","end_of_month","discount_percent","discount_days","late_penalty_rate",
       "recovery_indemnity_minor","clauses"],"money":["recovery_indemnity_minor"]},
    {"table":"charge_codes","entity":"charge_codes","list":true,"rev":true,"name":"code","gone":"never",
     "columns":["code","label","vat_mode","auto","amount_minor","free_from_minor","active"],"money":["amount_minor","free_from_minor"],
     "vat":{"vat_rate":"vat_rate_id"}},
    {"table":"guest_pass_offers","entity":"guest_passes","list":true,"name":"name","price":"price_cents",
     "columns":["name","unit","price_cents","active"],"money":["price_cents"],"vat":{"vat_rate":"vat_rate_id"}},
    {"table":"price_rule_lines","entity":"price_rules","list":true,"rev":true,"late":true,"gone":"never",
     "match":["product","place","class_room","unit","from_units"],"must":["product","place","class_room","price"],
     "columns":["unit","from_units","to_units","mode","price_minor","active"],"money":["price_minor"],"place":true,
     "refs":{"product":["session_entitlement_products","product_id"],"class_room":["session_rooms","session_room_id"]}},
    {"table":"price_rule_fallbacks","entity":"price_rules","list":true,"late":true,"gone":"never","match":["place"],"must":["place"],
     "columns":[],"place":true},
    {"table":"space_rental_fees","entity":"space_rental","list":true,"late":true,"gone":"never","match":["place","unit"],"must":["place","price"],
     "columns":["unit","fee_cents"],"money":["fee_cents"],"place":true}
  ]$json$::jsonb;
$function$;

-- ── lists that are written the same way ─────────────────────────────────────────────────────────────────────────
-- The place of a plan by its path, written as the preview of a plan writes it: L:level, O:level/office,
-- D:level/office/desk or S:level/office/desk/seat; a place without a name is told by where it stands.
create or replace function public.configuration_places(p_workspace_id uuid)
returns table(path text, kind text, id uuid) language sql stable security definer set search_path to 'public' as $function$
  with o as (select o.id, l.name || '/' || coalesce(nullif(o.name, ''), 'xy:' || o.x || ',' || o.y) as p
               from public.levels l join public.offices o on o.level_id = l.id where l.workspace_id = p_workspace_id),
  d as (select d.id, o.p || '/' || coalesce(nullif(d.name, ''), 'xy:' || d.x || ',' || d.y) as p from public.desks d join o on o.id = d.office_id)
  select 'L:' || l.name, 'level', l.id from public.levels l where l.workspace_id = p_workspace_id
  union all select 'O:' || o.p, 'office', o.id from o
  union all select 'D:' || d.p, 'desk', d.id from d
  union all select 'S:' || d.p || '/' || coalesce(nullif(s.name, ''), 'xy:' || s.x || ',' || s.y), 'seat', s.id from public.seats s join d on d.id = s.desk_id;
$function$;

-- What a person calls a row that has no name of its own: the names of what it is about, then its unit.
create or replace function public.configuration_row_title(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_tables jsonb)
returns text language plpgsql stable security definer set search_path to 'public' as $function$
declare v_out text[] := '{}'; v_f text; v_k text; v_target jsonb; v_local jsonb;
begin
  if p_spec ? 'name' then return nullif(p_row->>(p_spec->>'name'), ''); end if;
  for v_f in select jsonb_array_elements_text(coalesce(p_spec->'match', '[]'::jsonb)) loop
    if p_spec->'refs' ? v_f then
      select e.value into v_target from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_spec->'refs'->v_f->>0;
      for v_k in select x from jsonb_path_query(p_row->v_f, 'strict $.**') j(v), lateral (select j.v #>> '{}') t(x) where jsonb_typeof(j.v) = 'string' loop
        select e.value into v_local from jsonb_array_elements(case when jsonb_typeof(p_tables->(v_target->>'table')) = 'array' then p_tables->(v_target->>'table') else '[]'::jsonb end) e
         where e.value->>'row_key' = v_k limit 1;
        v_local := coalesce(v_local, public.configuration_row_local(p_workspace_id, v_target->>'table',
          public.configuration_row_find(p_workspace_id, v_target->>'table', v_k)));
        v_out := v_out || coalesce(v_local->>'name', v_local->>'label');
      end loop;
    elsif v_f = 'place' then v_out := v_out || regexp_replace(p_row->>v_f, '^[LODS]:', '');
    else v_out := v_out || (p_row->>v_f); end if;
  end loop;
  return nullif(array_to_string(v_out, ' · '), '');
end;
$function$;

-- One row of a list as a configuration states it, added to its plain columns.
create or replace function public.configuration_list_out(p_workspace_id uuid, p_spec jsonb, p_data jsonb, p_out jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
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
$function$;

-- The rows of a list that travel: nothing retired, nothing agreed for one teacher, and of what every business is given
-- only what was changed. A group stands before its sub-groups.
create or replace function public.configuration_list_export(p_workspace_id uuid, p_spec jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_out jsonb; v_table text := p_spec->>'table';
begin
  execute format('select jsonb_agg(public.configuration_row_out($1, %1$L, to_jsonb(t)) order by %3$s, t.id) from public.%1$I t where t.workspace_id = $1 and (%2$s)', v_table,
    case v_table
      when 'expense_categories' then $w$t.retired_at is null and public.configuration_list_own('expense_categories', to_jsonb(t))$w$
      when 'payment_term_profiles' then $w$t.retired_at is null and (t.is_default or public.configuration_list_own('payment_term_profiles', to_jsonb(t)))$w$
      when 'customer_groups' then 't.archived_at is null'
      when 'price_rule_lines' then 't.active and t.practitioner_id is null'
      when 'unit_conversions' then 't.authored and not t.needs_review'
      else 'true' end,
    case v_table when 'item_groups' then '(t.parent_id is not null), t.name' when 'price_rule_lines' then 't.unit, t.from_units' else 't.created_datetime' end)
    into v_out using p_workspace_id;
  return coalesce(v_out, '[]'::jsonb);
end;
$function$;

-- Whether a row of a list says more than what every business is given: its own, or a given one that was changed.
create or replace function public.configuration_list_own(p_table text, p_data jsonb)
returns boolean language sql immutable set search_path to 'public' as $function$
  select not coalesce((p_data->>'built_in')::boolean, false) or coalesce(p_data->>'label', '') <> '' or p_data->>'retired_at' is not null
    or case p_table when 'expense_categories' then num_nonnulls(p_data->>'vat_rate_percent', p_data->>'deductible_percent') > 0
         else coalesce((p_data->>'end_of_month')::boolean, false) or coalesce(p_data->'clauses', '{}'::jsonb) <> '{}'::jsonb
           or num_nonnulls(p_data->>'discount_percent', p_data->>'late_penalty_rate', p_data->>'recovery_indemnity_minor') > 0 end;
$function$;

-- An arriving row of a list in the words of this business: without the amounts of another currency and the rates of
-- another country, every reference by its own key. missing names what fell away.
create or replace function public.configuration_list_here(p_workspace_id uuid, p_spec jsonb, p_row jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_row jsonb; v_missing text[] := '{}'; r record; v_k text; v_id uuid; v_keys jsonb; w public.workspaces; v_table text := p_spec->>'table';
begin
  select * into w from public.workspaces where id = p_workspace_id;
  -- only what the list names; a field nobody knows here is no difference
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_row from jsonb_each(p_row)
   where p_spec->'columns' ? key or p_spec->'refs' ? key or p_spec->'vat' ? key or key = 'place' and p_spec ? 'place';
  if p_spec ? 'money' and upper(coalesce(p_row->>'currency', '')) is distinct from upper(w.currency_code) then
    if exists (select 1 from jsonb_array_elements_text(p_spec->'money') m where v_row->>m is not null) then v_missing := v_missing || 'price'::text; end if;
    v_row := v_row - array(select jsonb_array_elements_text(p_spec->'money'));
    if v_table = 'charge_codes' and v_missing <> '{}' then v_row := v_row || '{"auto": "none", "active": false}'::jsonb; end if;
    -- a variant without its own price would be sold at the price of the goods
    if v_table = 'item_variants' and v_missing <> '{}' then v_row := v_row || '{"active": false}'::jsonb; end if;
  end if;
  if p_spec ? 'price' and v_row->>(p_spec->>'price') is null then
    v_row := v_row - (p_spec->>'price');
    if v_missing = '{}' then v_missing := v_missing || 'no_price'::text; end if;
  end if;
  if p_spec ? 'rates' and upper(coalesce(p_row->>'country', '')) is distinct from upper(w.country_code) then
    if exists (select 1 from jsonb_array_elements_text(p_spec->'rates') m where v_row->>m is not null) then v_missing := v_missing || 'rate'::text; end if;
    v_row := v_row - array(select jsonb_array_elements_text(p_spec->'rates'));
  end if;
  for v_k in select jsonb_object_keys(coalesce(p_spec->'vat', '{}'::jsonb)) loop
    if v_row->>v_k is not null and not exists (select 1 from public.vat_rates v where v.workspace_id = p_workspace_id and v.label = v_row->>v_k and v.active) then
      v_row := v_row - v_k; v_missing := v_missing || v_k;
      if v_table = 'charge_codes' then v_row := v_row || '{"vat_mode": "follow", "active": false}'::jsonb; end if;
    end if;
  end loop;
  for v_k in select jsonb_array_elements_text(coalesce(p_spec->'units', '[]'::jsonb)) loop
    if v_row->>v_k is not null and not exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_row->>v_k and not u.archived) then
      v_row := v_row - v_k; v_missing := v_missing || v_k;
    end if;
  end loop;
  for r in select key, value->>0 as target from jsonb_each(coalesce(p_spec->'refs', '{}'::jsonb)) where v_row ? key loop
    v_keys := '[]'::jsonb;
    for v_k in select j.v #>> '{}' from jsonb_path_query(v_row->r.key, 'strict $.**') j(v) where jsonb_typeof(j.v) = 'string' loop
      v_id := public.configuration_row_find(p_workspace_id, r.target, v_k);
      if v_id is null then v_missing := v_missing || r.key; else v_keys := v_keys || to_jsonb(public.configuration_row_key(r.target, p_workspace_id, v_id)); end if;
    end loop;
    if r.key = any (v_missing) then v_row := v_row - r.key;
    elsif jsonb_typeof(v_row->r.key) = 'array' then
      v_row := v_row || jsonb_build_object(r.key, coalesce((select jsonb_agg(distinct k order by k) from jsonb_array_elements_text(v_keys) k), '[]'::jsonb));
    elsif v_keys <> '[]'::jsonb then v_row := v_row || jsonb_build_object(r.key, v_keys->0); end if;
  end loop;
  if v_row->>'place' is not null and (select count(*) from public.configuration_places(p_workspace_id) p where p.path = v_row->>'place') <> 1 then
    v_row := v_row - 'place'; v_missing := v_missing || 'place'::text;
  end if;
  -- what a row cannot be without and does not say is missing as well
  if v_table = 'price_rule_lines' then
    if v_missing && array['product', 'place', 'class_room'] is not true and num_nonnulls(v_row->>'product', v_row->>'place', v_row->>'class_room') <> 1 then
      v_missing := v_missing || 'place'::text;
    end if;
    if v_row->>'price_minor' is null and not 'price' = any (v_missing) then v_missing := v_missing || 'price'::text; end if;
  else
    v_missing := v_missing || array(select m from jsonb_array_elements_text(coalesce(p_spec->'must', '[]'::jsonb)) m
      where m <> all (v_missing) and case when m = 'price' then v_row->>(p_spec->'money'->>0) is null else coalesce(v_row->m, 'null') in ('null', '[]') end);
  end if;
  if v_table = 'item_units' and not 'item' = any (v_missing) and (p_row->>'base' is distinct from (select s.inventory_unit from public.services s
         where s.workspace_id = p_workspace_id and s.id = public.configuration_row_find(p_workspace_id, 'services', v_row->>'item'))
       or exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_row->>'unit' and u.archived)) then
    v_missing := v_missing || 'unit'::text;
  end if;
  return jsonb_build_object('row', v_row, 'missing', to_jsonb(array(select distinct m from unnest(v_missing) m order by m)));
end;
$function$;

-- Whether everything a row lacks comes with the same arrival: its place in the plan, or the rows it refers to.
create or replace function public.configuration_row_promised(p_spec jsonb, p_row jsonb, p_missing jsonb, p_tables jsonb)
returns boolean language sql immutable set search_path to 'public' as $function$
  select coalesce(bool_and(case
      when m = 'place' and p_row->>'place' is not null then exists (select 1 from public.floor_plan_rows(p_tables->'floor_plan') f where f.key = p_row->>'place')
      when p_spec->'refs' ? m and coalesce(p_row->m, 'null') not in ('null', '[]') then not exists (
        select 1 from jsonb_path_query(p_row->m, 'strict $.**') j(v) where jsonb_typeof(j.v) = 'string' and not exists (
          select 1 from jsonb_array_elements(case when jsonb_typeof(p_tables->(p_spec->'refs'->m->>0)) = 'array' then p_tables->(p_spec->'refs'->m->>0) else '[]'::jsonb end) e
           where e.value->>'row_key' = j.v #>> '{}'))
      -- the unit of goods that come along is told by the goods
      when m = 'unit' and p_spec->>'table' = 'item_units' then exists (select 1 from jsonb_array_elements(coalesce(p_tables->'services', '[]'::jsonb)) e
        where e.value->>'row_key' = p_row->>'item' and e.value->>'inventory_unit' = p_row->>'base')
      when p_spec->'units' ? m then exists (select 1 from jsonb_array_elements(coalesce(p_tables->'workspace_units', '[]'::jsonb)) e where e.value->>'code' = p_row->>m)
      else false end), true)
    from jsonb_array_elements_text(p_missing) m where p_spec->'must' ? m;
$function$;

-- The fields of a row, already in the words of this business, as the columns that hold them.
create or replace function public.configuration_list_columns(p_workspace_id uuid, p_spec jsonb, p_row jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_out jsonb; r record; v_place record;
begin
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_out from jsonb_each(p_row) where p_spec->'columns' ? key;
  for r in select key, value #>> '{}' as col from jsonb_each(coalesce(p_spec->'vat', '{}'::jsonb)) where p_row ? key loop
    v_out := v_out || jsonb_build_object(r.col, public.import_vat_rate_id(p_workspace_id, p_row->>r.key));
  end loop;
  for r in select key, value->>0 as target, value->>1 as col from jsonb_each(coalesce(p_spec->'refs', '{}'::jsonb)) where p_row ? key loop
    v_out := v_out || jsonb_build_object(r.col, case when r.key = 'values' then to_jsonb((
        select string_agg(x.dimension_id::text || ':' || x.id::text, ',' order by x.dimension_id::text) from public.item_dimension_values x
         where x.workspace_id = p_workspace_id and x.id in (select public.configuration_row_find(p_workspace_id, r.target, k) from jsonb_array_elements_text(p_row->'values') k)))
      else to_jsonb(public.configuration_row_find(p_workspace_id, r.target, p_row->>r.key)) end);
  end loop;
  if p_spec ? 'place' and p_row ? 'place' then
    select p.kind, p.id into v_place from public.configuration_places(p_workspace_id) p where p.path = p_row->>'place';
    v_out := v_out || jsonb_build_object('office_id', case when v_place.kind = 'office' then v_place.id end);
    if p_spec->>'table' <> 'price_rule_fallbacks' then v_out := v_out || jsonb_build_object('level_id', case when v_place.kind = 'level' then v_place.id end); end if;
    if p_spec->>'table' <> 'space_rental_fees' then
      v_out := v_out || jsonb_build_object('desk_id', case when v_place.kind = 'desk' then v_place.id end, 'seat_id', case when v_place.kind = 'seat' then v_place.id end);
    end if;
  end if;
  return v_out;
end;
$function$;

-- The local row that says the same as an arriving one where no name tells it: equal in every field of match.
create or replace function public.configuration_list_match(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_taken uuid[], p_except uuid)
returns uuid language plpgsql stable security definer set search_path to 'public' as $function$
declare v_id uuid; v_want jsonb; v_table text := p_spec->>'table';
begin
  select public.configuration_list_columns(p_workspace_id, p_spec, jsonb_object_agg(m, coalesce(p_row->m, 'null'))) into v_want from jsonb_array_elements_text(p_spec->'match') m;
  if v_table = 'price_rule_lines' then v_want := v_want || '{"practitioner_id": null}'::jsonb; end if;
  execute format('select t.id from public.%I t where t.workspace_id = $1 and t.id is distinct from $4 and (lower(to_jsonb(t)::text)::jsonb @> lower($2::text)::jsonb%s)
      order by t.id = any ($3), %s t.created_datetime, t.id limit 1', v_table,
    -- a conversion is the same one in either direction
    case v_table when 'unit_conversions' then ' or t.from_unit = $2->>''to_unit'' and t.to_unit = $2->>''from_unit''' else '' end,
    case v_table when 'price_rule_lines' then 'not t.active,' else '' end) into v_id using p_workspace_id, v_want, p_taken, p_except;
  return v_id;
end;
$function$;

-- What stands here for an arriving row of a list that has no key yet: id, and own when it is a given row the business
-- changed itself.
create or replace function public.configuration_list_known(p_workspace_id uuid, p_spec jsonb, p_arriving jsonb, p_row jsonb, p_taken uuid[])
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_data jsonb; v_table text := p_spec->>'table';
begin
  if p_spec ? 'coded' and coalesce((p_arriving->>'built_in')::boolean, false) then
    execute format('select to_jsonb(t) from public.%I t where t.workspace_id = $1 and t.built_in and t.code = $2', v_table) into v_data using p_workspace_id, p_arriving->>'code';
    return case when v_data is not null then jsonb_build_object('id', v_data->'id', 'given', true, 'own', public.configuration_list_own(v_table, v_data)) end;
  elsif p_spec ? 'match' then
    return jsonb_build_object('id', public.configuration_list_match(p_workspace_id, p_spec, p_row, p_taken, null), 'given', false, 'own', false);
  end if;
  return null;
end;
$function$;

-- Whether a new price would lie over one the business has itself, for a place, a unit and a number of units.
create or replace function public.configuration_band_taken(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_taken uuid[])
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select exists (
    select 1 from public.price_rule_lines l, (select public.configuration_list_columns(p_workspace_id, p_spec, p_row) as c) x
     where l.workspace_id = p_workspace_id and l.active and l.practitioner_id is null and l.id <> all (p_taken) and l.unit = p_row->>'unit'
       and coalesce(l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id)::text
         = coalesce(x.c->>'product_id', x.c->>'level_id', x.c->>'office_id', x.c->>'desk_id', x.c->>'seat_id', x.c->>'session_room_id')
       and l.from_units <= coalesce((p_row->>'to_units')::int, 2147483647) and coalesce(l.to_units, 2147483647) >= (p_row->>'from_units')::int);
$function$;

-- Writes the decided values of one row of a list and returns its id. Only columns of the list are ever written.
create or replace function public.configuration_list_write(p_workspace_id uuid, p_spec jsonb, p_id uuid, p_set jsonb, p_row jsonb)
returns uuid language plpgsql security definer set search_path to 'public' as $function$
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
$function$;

-- How many weeks ahead the timetable is made: the one setting of the classes that stands in a table of its own. p_write
-- false: the item of the preview; true: writes it and returns what stayed out.
create or replace function public.configuration_session_weeks(p_workspace_id uuid, p_rows jsonb, p_mode text, p_write boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_in jsonb; v_own int; v_code text;
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then return '[]'::jsonb; end if;
  v_in := p_rows->0->'generate_weeks_ahead';
  if jsonb_array_length(p_rows) > 1 or coalesce(v_in #>> '{}', '') !~ '^([1-9]|[1-4][0-9]|5[0-2])$' then
    perform public.refuse('DKG11', '{"field": "session_settings"}'::jsonb, 'the weeks the timetable is made ahead are one number from 1 to 52');
  end if;
  select s.generate_weeks_ahead into v_own from public.session_settings s where s.workspace_id = p_workspace_id;
  if v_own = (v_in #>> '{}')::int then return '[]'::jsonb; end if;
  v_code := case when v_own is not null and p_mode = 'merge' then 'kept_here' when not public.feature_effective(p_workspace_id, 'sessions') then 'feature' end;
  if not p_write then
    return jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('scope', 'row', 'op', case when v_own is null then 'add' else 'change' end, 'key', 'generate_weeks_ahead', 'reason', v_code))
      || jsonb_build_object('before', case when v_own is not null then jsonb_build_object('generate_weeks_ahead', v_own) end, 'attention', v_code is not null,
           'after', jsonb_build_object('generate_weeks_ahead', case when v_code = 'kept_here' then to_jsonb(v_own) else v_in end)));
  elsif v_code is not null then
    return jsonb_build_array(jsonb_build_object('entity', 'session_settings', 'code', v_code, 'name', 'generate_weeks_ahead', 'reason', 'the timetable is made as far ahead as it is here'));
  end if;
  insert into public.session_settings (workspace_id, generate_weeks_ahead) values (p_workspace_id, (v_in #>> '{}')::int)
  on conflict (workspace_id) do update set generate_weeks_ahead = excluded.generate_weeks_ahead;
  return '[]'::jsonb;
end;
$function$;

-- ── import, preview and check ───────────────────────────────────────────────────────────────────────────────────
-- Writes the lists of a configuration and returns what was left out, each with its code. p_late: those that name a place
-- of the plan, written once the plan stands.
create or replace function public.configuration_lists_import(p_workspace_id uuid, p_tables jsonb, p_mode text, p_late boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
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
$function$;

-- Writes everything of a configuration that needs no place of the plan: the kinds, the settings, the answers of the setup
-- and the lists; returns what was left out, each with its code.
-- restates 1463: the lists go into a function of their own
create or replace function public.configuration_rows_import(p_workspace_id uuid, p_ws jsonb, p_tables jsonb, p_mode text)
returns jsonb language sql security definer set search_path to 'public' as $function$
  select public.configuration_settings_import(p_workspace_id, p_ws, p_tables->'business_settings', p_mode)
    || public.configuration_setup_import(p_workspace_id, p_tables->'workspace_setup_journeys')
    || public.configuration_session_weeks(p_workspace_id, p_tables->'session_settings', p_mode, true)
    || public.configuration_lists_import(p_workspace_id, p_tables, p_mode, false);
$function$;

-- What the import would do with the rows of one table, as items of the change set. p_tables: everything that arrives with
-- them, so that a row is not told to stay out for want of a place or a row that comes along.
create or replace function public.configuration_rows_items_beside(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text, p_tables jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_d jsonb; v_name text; v_seen uuid[] := '{}'; v_r record;
  v_spec jsonb; v_title text; v_new text[] := '{}'; v_same text;
  v_taken uuid[] := public.configuration_rows_taken(p_workspace_id, p_table, p_rows);
begin
  select e.value->>'name', e.value into v_name, v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_d := public.configuration_row_decide(p_workspace_id, p_table, v_row, p_mode, v_taken);
    v_title := coalesce(nullif(v_row->>v_name, ''), v_row->>'code', public.configuration_row_title(p_workspace_id, v_spec, v_row, p_tables));
    -- the second of a name in one file: the import finds the first one written, so the preview says the same
    if v_d->>'op' = 'add' and v_spec ? 'gone' then
      v_same := lower(btrim(case when v_spec ? 'match' then (select jsonb_agg(v_row->f order by n) from jsonb_array_elements_text(v_spec->'match') with ordinality m(f, n))::text else v_title end));
      if v_same = any (v_new) then v_d := v_d || '{"op": "clash"}'::jsonb; else v_new := v_new || v_same; end if;
    end if;
    if v_d->>'id' is not null then v_seen := v_seen || (v_d->>'id')::uuid; v_taken := v_taken || (v_d->>'id')::uuid; end if;
    if v_d->>'op' <> 'same' or jsonb_array_length(v_d->'kept') > 0 then
      v_out := v_out || (jsonb_build_object('scope', 'row', 'op', case when v_d->>'op' in ('add', 'refuse') then 'add' else 'change' end,
        'key', v_title, 'before', v_d->'local', 'after', coalesce(v_d->'local', '{}'::jsonb) || (v_d->'set'),
        'attention', v_d->>'op' = 'clash' or v_d->>'op' = 'refuse' and not public.configuration_row_promised(v_spec, v_row, v_d->'missing', p_tables) or jsonb_array_length(v_d->'kept') > 0)
        || case when v_d->>'op' = 'clash' then '{"reason": "clash"}'::jsonb
                when v_d->>'op' = 'refuse' and not public.configuration_row_promised(v_spec, v_row, v_d->'missing', p_tables)
                  then jsonb_build_object('reason', case when v_d->'missing' ? 'price' then 'currency' else 'unlinked' end, 'fields', v_d->'missing')
                when jsonb_array_length(v_d->'kept') > 0 then jsonb_build_object('reason', 'changed_here', 'fields', v_d->'kept') else '{}'::jsonb end);
    end if;
  end loop;
  if p_mode = 'mirror' and p_table in ('services', 'session_entitlement_products', 'guest_pass_offers', 'charge_codes', 'price_rule_lines')
     and not exists (select 1 from jsonb_array_elements(p_rows) e where public.configuration_row_here(p_workspace_id, p_table, e.value)->'missing' ? 'price') then
    for v_r in execute format('select public.configuration_row_out($1, %1$L, to_jsonb(t)) as data from public.%1$I t where t.workspace_id = $1 and t.active and t.id <> all ($2)%2$s order by t.%3$I, t.id',
        p_table, case p_table when 'session_entitlement_products' then ' and t.legacy is null' when 'price_rule_lines' then ' and t.practitioner_id is null' else '' end,
        coalesce(v_name, 'id')) using p_workspace_id, v_seen loop
      v_out := v_out || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', coalesce(v_r.data->>v_name, public.configuration_row_title(p_workspace_id, v_spec, v_r.data, '{}'::jsonb)), 'before', v_r.data, 'after', null, 'attention', false);
    end loop;
  end if;
  return v_out;
end;
$function$;

-- The same for rows that arrive with nothing else.
-- restates 1463: one line, for rows that arrive with nothing else
create or replace function public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select public.configuration_rows_items_beside(p_workspace_id, p_table, p_rows, p_mode, '{}'::jsonb);
$function$;

-- Refuses to save a configuration of which any text, of a list, of the plan, of a setting of the business or of its own
-- name and description, names a person (a member or a teacher, as a word of its own) or carries an address, a number or
-- an account of the source. The refusal names the part and the field, never the text.
-- restates 1463: 17 of 48 lines change
create or replace function public.configuration_text_check(p_workspace_id uuid, p_config jsonb)
returns void language plpgsql stable security definer set search_path to 'public' as $function$
declare v_r record; v_needles text[]; v_low text;
begin
  select array(
    select distinct lower(btrim(n)) from public.workspaces w, unnest(array[w.street, w.address, w.legal_id, w.vat_id, w.whatsapp_group, w.invite_code,
        w.payment_instructions->>'iban']) n where w.id = p_workspace_id and char_length(btrim(coalesce(n, ''))) >= 4
    union
    select lower(k) from public.whatsapp_link_words(p_workspace_id) k
    union
    select distinct lower(btrim(t.display_name)) from public.session_practitioners t where t.workspace_id = p_workspace_id and char_length(btrim(t.display_name)) >= 4
    union
    select distinct lower(btrim(v)) from public.members m left join public.profiles p on p.id = m.user_id left join auth.users u on u.id = m.user_id,
      lateral unnest(array[m.managed_name, p.display_name, u.email::text]) v
     where m.workspace_id = p_workspace_id and char_length(btrim(coalesce(v, ''))) >= 4) into v_needles;
  -- as patterns: the letters around it end the word; the accented ones are named, because not every database knows them
  v_needles := array(select '(^|[^[:alnum:]À-ɏ])' || regexp_replace(n, '([^[:alnum:]\sÀ-ɏ])', '\\\1', 'g') || '($|[^[:alnum:]À-ɏ])' from unnest(v_needles) n);
  -- each text as it is written, never the JSON around it: there a line break is a letter, and hides the word after it
  for v_r in with texts(entity, tab, field, value) as (
      select coalesce(s.value->>'entity', t.key), t.key, f.key, f.value
        from jsonb_each(coalesce(p_config->'tables', '{}'::jsonb)) t
        left join lateral (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = t.key) s on true,
        lateral jsonb_array_elements(case when jsonb_typeof(t.value) = 'array' then t.value else '[]'::jsonb end) r,
        lateral jsonb_each(case when jsonb_typeof(r.value) = 'object' then r.value else '{}'::jsonb end) f
       where t.key <> 'floor_plan'
      union all
      select w.key, 'workspace', w.key, w.value from jsonb_each(coalesce(p_config->'workspace', '{}'::jsonb)) w
      union all
      -- the plan is a tree: every level, place and seat of it, field by field
      select 'floor_plan', 'floor_plan', f.key, f.value from jsonb_path_query(coalesce(nullif(p_config->'floor_plan', 'null'), '[]'::jsonb), 'strict $.**') o(value),
        lateral jsonb_each(case when jsonb_typeof(o.value) = 'object' then o.value else '{}'::jsonb end) f where jsonb_typeof(f.value) = 'string')
    select t.entity, t.tab, t.field, x.txt
      from texts t, lateral (select v.value #>> '{}' from jsonb_path_query(t.value, 'strict $.**') v(value) where jsonb_typeof(v.value) = 'string'
                             union all
                             select k from jsonb_path_query(t.value, 'strict $.**') o(value),
                                    jsonb_object_keys(case when jsonb_typeof(o.value) = 'object' then o.value else '{}'::jsonb end) k) x(txt)
     -- a key and the path of a picture are no text a person wrote
     where t.field not in ('row_key', 'activity', 'service', 'activities', 'rooms', 'group', 'parent', 'item', 'values', 'product',
       'class_room', 'dimension', 'background_path', 'storage_path')
    union all
    select 'the configuration', 'template', t.key, t.value from jsonb_each_text(coalesce(p_config->'template', '{}'::jsonb)) t loop
    v_low := lower(v_r.txt);
    if v_low ~ '[^\s@]+@[^\s@]+\.[a-z]{2,}' or v_low ~ '(\+|\m00|\m0)[0-9]([ ./()-]*[0-9]){7,}' or v_low ~ '\m[a-z]{2}[0-9]{2}( ?[a-z0-9]{4}){3,}'
       or exists (select 1 from unnest(v_needles) n where v_low ~ n) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_r.tab || '.' || v_r.field, 'reason', 'names_a_person'),
        format('a text of %s names a person or holds an address, a telephone number or an account; take it out before sharing', v_r.entity));
    end if;
  end loop;
end;
$function$;

-- What a configuration file would do here, changing nothing: every part with its rows, and what would stay out. The
-- second is read from the import itself, which runs and is taken back.
create or replace function public.preview_workspace_configuration(p_workspace_id uuid, p_configuration jsonb, p_mode text default 'merge')
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_fence jsonb; v_entities text[]; v_set jsonb; v_done jsonb; v_why text;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', null, 'only someone who configures this business previews a configuration');
  end if;
  if p_mode not in ('mirror', 'merge') then perform public.refuse('DKN02', '{"field": "import_mode"}'::jsonb, 'unknown import mode'); end if;
  v_fence := public.configuration_source_fence(p_workspace_id, p_configuration)->'configuration';
  select coalesce(array_agg(e.value->>'key' order by e.ordinality), '{}') into v_entities
    from jsonb_array_elements(public.deployable_entities()) with ordinality e
   where exists (select 1 from jsonb_array_elements_text(e.value->'tables') t where v_fence->'tables' ? t)
      or exists (select 1 from jsonb_array_elements_text(e.value->'workspace_keys') k where v_fence->'workspace' ? k);
  v_set := public.configuration_change_set(p_workspace_id, v_fence, v_entities, p_mode);
  begin
    v_done := public.import_workspace_configuration(p_workspace_id, p_configuration, p_mode);
    perform public.refuse('DKG11', '{"reason": "preview_taken_back"}'::jsonb, 'a preview changes nothing');
  exception when sqlstate 'DKG11' then
    -- a refusal of the import itself is the answer of the preview as well
    get stacked diagnostics v_why = pg_exception_detail;
    if v_why is distinct from '{"reason": "preview_taken_back"}'::jsonb::text then raise; end if;
  end;
  return jsonb_build_object('entities', v_set->'entities', 'refused', coalesce(v_done->'refused', '[]'::jsonb));
end;
$function$;

revoke execute on function public.configuration_places(uuid) from public, anon, authenticated;
revoke execute on function public.configuration_row_title(uuid,jsonb,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_out(uuid,jsonb,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_export(uuid,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_own(text,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_here(uuid,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_row_promised(jsonb,jsonb,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_columns(uuid,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_list_match(uuid,jsonb,jsonb,uuid[],uuid) from public, anon, authenticated;
revoke execute on function public.configuration_list_known(uuid,jsonb,jsonb,jsonb,uuid[]) from public, anon, authenticated;
revoke execute on function public.configuration_band_taken(uuid,jsonb,jsonb,uuid[]) from public, anon, authenticated;
revoke execute on function public.configuration_list_write(uuid,jsonb,uuid,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_session_weeks(uuid,jsonb,text,boolean) from public, anon, authenticated;
revoke execute on function public.configuration_rows_items_beside(uuid,text,jsonb,text,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_lists_import(uuid,jsonb,text,boolean) from public, anon, authenticated;
revoke execute on function public.preview_workspace_configuration(uuid,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_row_spec() from public, anon, authenticated;
revoke execute on function public.configuration_rows_items(uuid,text,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_rows_import(uuid,jsonb,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_text_check(uuid,jsonb) from public, anon, authenticated;
grant execute on function public.preview_workspace_configuration(uuid,jsonb,text) to authenticated;

-- ── the functions that exist take the lists in ──────────────────────────────────────────────────────────────────
-- Replaces the one place a pattern names; null when it is not there exactly once.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

do $do$
declare v_p record; v_def text;
begin
  for v_p in select * from (values
    ('configuration_row_out(uuid,text,jsonb)', $p$select jsonb_object_agg\(c, p_data->c\) into v_out$p$,
      $n$select coalesce(jsonb_object_agg(c, p_data->c), '{}'::jsonb) into v_out$n$),
    ('configuration_row_out(uuid,text,jsonb)', $p$if p_table = 'service_categories' then$p$,
      $n$if v_spec ? 'list' then return public.configuration_list_out(p_workspace_id, v_spec, p_data, v_out); end if;
  if p_table = 'service_categories' then$n$),
    ('configuration_row_out(uuid,text,jsonb)', $p$'activity', case when$p$,
      $n$'group', case when p_data->>'group_id' is not null then public.configuration_row_key('item_groups', p_workspace_id, (p_data->>'group_id')::uuid) end,
      'activity', case when$n$),
    ('configuration_rows_export(uuid,text)', $p$v_where := case p_table$p$,
      $n$if (select e.value ? 'list' from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then
    return public.configuration_list_export(p_workspace_id, (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table));
  end if;
  v_where := case p_table$n$),
    ('configuration_row_here(uuid,text,jsonb)', $p$if p_table in \('services', 'session_entitlement_products'\) then$p$,
      $n$if (select e.value ? 'list' from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then
    return public.configuration_list_here(p_workspace_id, (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table), p_row);
  end if;
  if p_table in ('services', 'session_entitlement_products') then$n$),
    ('configuration_row_here(uuid,text,jsonb)', $p$if p_table = 'services' then$p$,
      $n$if p_table = 'services' and v_row->>'inventory_unit' is not null and not exists (select 1 from public.workspace_units u
       where u.workspace_id = p_workspace_id and u.code = v_row->>'inventory_unit' and not u.archived) then
    v_row := v_row - 'inventory_unit'; v_missing := v_missing || 'inventory_unit'::text;
  end if;
  if p_table = 'services' then$n$),
    ('configuration_row_here(uuid,text,jsonb)', $p$\('services', 'activity', 'service_categories'\),$p$,
      $n$('services', 'activity', 'service_categories'), ('services', 'group', 'item_groups'),$n$),
    ('configuration_row_decide(uuid,text,jsonb,text,uuid[])', $p$v_unbound boolean;$p$,
      $n$v_unbound boolean; v_known jsonb;$n$),
    ('configuration_row_decide(uuid,text,jsonb,text,uuid[])', $p$v_missing := v_here->'missing';$p$,
      $n$v_missing := v_here->'missing';
  if v_spec ? 'must' and v_missing ?| array(select jsonb_array_elements_text(v_spec->'must')) then
    return jsonb_build_object('op', 'refuse', 'id', null, 'brought', false, 'set', '{}'::jsonb, 'applied', '{}'::jsonb, 'missing', v_missing, 'kept', '[]'::jsonb);
  end if;$n$),
    ('configuration_row_decide(uuid,text,jsonb,text,uuid[])', $p$if p_table = 'workspace_units' then v_in := v_here->'row'; end if;$p$,
      $n$if v_spec->'columns' ? 'code' then v_in := v_here->'row'; end if;$n$),
    ('configuration_row_decide(uuid,text,jsonb,text,uuid[])', $p$if v_id is null and btrim\(coalesce\(p_row->>\(v_spec->>'name'\), ''\)\) <> '' then$p$,
      $n$-- the goods here are counted in their unit, and what was counted stays true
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
  if v_id is null and btrim(coalesce(p_row->>(v_spec->>'name'), '')) <> '' then$n$),
    ('configuration_row_decide(uuid,text,jsonb,text,uuid[])', $p$if v_f = v_spec->>'name' and$p$,
      $n$-- two rows that say the same would be one row twice
      if v_spec->'match' ? v_f and public.configuration_list_match(p_workspace_id, v_spec, v_local || jsonb_build_object(v_f, v_in->v_f), '{}', v_id) is not null then
        v_kept := v_kept || v_f; continue;
      end if;
      if v_f = v_spec->>'name' and$n$),
    ('configuration_row_write(uuid,text,uuid,jsonb,jsonb)', $p$if p_table = 'services' then$p$,
      $n$if (select e.value ? 'list' from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then
    return public.configuration_list_write(p_workspace_id, (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table), p_id, p_set, p_row);
  end if;
  if p_table = 'services' then
    if v_set ? 'group' then
      v_set := v_set || jsonb_build_object('group_id', public.configuration_row_find(p_workspace_id, 'item_groups', v_set->>'group'));
    end if;$n$),
    ('configuration_row_write(uuid,text,uuid,jsonb,jsonb)', $p$array\['vat_rate_id', 'category_id',$p$,
      $n$array['vat_rate_id', 'group_id', 'category_id',$n$),
    ('configuration_rows_fence(jsonb,text)', $p$- 'offer_fees_cents'$p$,
      $n$- 'offer_fees_cents' - 'fee_cents'$n$),
    ('deployable_entities()', $p$,"whatsapp_group"$p$,
      $n$$n$),
    ('deployable_entities()', $p$\["workspace_units"\]$p$,
      $n$["workspace_units","unit_conversions"]$n$),
    ('deployable_entities()', $p$\["services"\]'::jsonb\)$p$,
      $n$["services","item_units"]'::jsonb)$n$),
    ('deployable_entities()', $p$jsonb_build_object\('key', 'features',$p$,
      $n$jsonb_build_object('key', 'item_groups', 'kind', 'master_data', 'requires', '["vat","units"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["item_groups"]'::jsonb),
    jsonb_build_object('key', 'item_variants', 'kind', 'master_data', 'requires', '["vat","services"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["item_dimensions","item_dimension_values","item_variants"]'::jsonb),
    jsonb_build_object('key', 'expense_categories', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["expense_categories"]'::jsonb),
    jsonb_build_object('key', 'customer_groups', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["customer_groups"]'::jsonb),
    jsonb_build_object('key', 'payment_terms', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["payment_term_profiles"]'::jsonb),
    jsonb_build_object('key', 'charge_codes', 'kind', 'master_data', 'requires', '["vat"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["charge_codes"]'::jsonb),
    jsonb_build_object('key', 'guest_passes', 'kind', 'master_data', 'requires', '["vat"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["guest_pass_offers"]'::jsonb),
    jsonb_build_object('key', 'session_settings', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'hours_booking',
      'workspace_keys', '[]'::jsonb, 'tables', '["session_settings"]'::jsonb),
    jsonb_build_object('key', 'price_rules', 'kind', 'master_data', 'requires', '["vat","passes","class_rooms","floor_plan"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["price_rule_lines","price_rule_fallbacks"]'::jsonb),
    jsonb_build_object('key', 'space_rental', 'kind', 'master_data', 'requires', '["vat","floor_plan"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["space_rental_fees"]'::jsonb),
    jsonb_build_object('key', 'features',$n$),
    ('export_workspace_configuration(uuid)', $p$'business_settings', public\.configuration_settings_export\(p_workspace_id\),$p$,
      $n$'business_settings', public.configuration_settings_export(p_workspace_id),
      'session_settings', coalesce((select jsonb_agg(jsonb_build_object('generate_weeks_ahead', s.generate_weeks_ahead)) from public.session_settings s where s.workspace_id = p_workspace_id), '[]'::jsonb),$n$),
    ('export_workspace_configuration(uuid)', $p$else '\{\}'::jsonb end \|\| jsonb_build_object\($p$,
      $n$else '{}'::jsonb end || (select jsonb_object_agg(e.value->>'table', public.configuration_rows_export(p_workspace_id, e.value->>'table'))
        from jsonb_array_elements(public.configuration_row_spec()) e where e.value ? 'list') || jsonb_build_object($n$),
    ('import_workspace_configuration(uuid,jsonb,text)', $p$return public\.export_workspace_configuration\(p_workspace_id\)$p$,
      $n$-- what names a place waits for the plan when the plan comes after this
  if p_configuration->>'plan_follows' is distinct from 'true' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.configuration_lists_import(p_workspace_id, v_t, p_mode, true));
  end if;
  return public.export_workspace_configuration(p_workspace_id)$n$),
    ('configuration_change_set(uuid,jsonb,text[],text)', $p$v_items := v_items \|\| public\.configuration_rows_items\(p_to, v_k, v_src_t->v_k, p_mode\);$p$,
      $n$v_items := v_items || public.configuration_rows_items_beside(p_to, v_k, v_src_t->v_k, p_mode, v_src_t);$n$),
    ('configuration_change_set(uuid,jsonb,text[],text)', $p$if v_k = 'workspace_setup_journeys' then$p$,
      $n$if v_k = 'session_settings' then
          v_items := v_items || public.configuration_session_weeks(p_to, v_src_t->v_k, p_mode, false);
          continue;
        end if;
        if v_k = 'workspace_setup_journeys' then$n$),
    ('configuration_change_set(uuid,jsonb,text[],text)', $p$v_k in \('business_settings', 'workspace_setup_journeys'\)$p$,
      $n$v_k in ('business_settings', 'workspace_setup_journeys', 'session_settings')$n$),
    ('entity_row_key(text,jsonb)', $p$when 'workspace_setup_journeys' then$p$,
      $n$when 'session_settings' then 'generate_weeks_ahead'
    when 'workspace_setup_journeys' then$n$),
    ('deploy_entities(uuid,uuid,text[])', $p$v_jobs jsonb := '\[\]'::jsonb;$p$,
      $n$v_jobs jsonb := '[]'::jsonb; v_refused jsonb;$n$),
    ('deploy_entities(uuid,uuid,text[])', $p$perform public\.import_workspace_configuration\(p_to, v_snapshot - 'tables' \|\|$p$,
      $n$v_refused := public.import_workspace_configuration(p_to, v_snapshot - 'tables' || jsonb_build_object('plan_follows', 'floor_plan' = any (p_entities)) ||$n$),
    ('deploy_entities(uuid,uuid,text[])', $p$'mirror'\);$p$,
      $n$'mirror')->'refused';$n$),
    ('deploy_entities(uuid,uuid,text[])', $p$v_snapshot->'tables'->'floor_plan'\)->'copy_jobs';$p$,
      $n$v_snapshot->'tables'->'floor_plan')->'copy_jobs';
    v_refused := coalesce(v_refused, '[]'::jsonb) || public.configuration_lists_import(p_to, v_snapshot->'tables', 'mirror', true);$n$),
    ('deploy_entities(uuid,uuid,text[])', $p$'copy_jobs', v_jobs\)$p$,
      $n$'copy_jobs', v_jobs, 'refused', coalesce(v_refused, '[]'::jsonb))$n$),
    ('rollback_deployment(uuid)', $p$v_d\.before - 'tables' \|\|$p$,
      $n$v_d.before - 'tables' || jsonb_build_object('plan_follows', v_d.before->'tables' ? 'floor_plan') ||$n$),
    ('rollback_deployment(uuid)', $p$v_d\.before->'tables'->'floor_plan'\);$p$,
      $n$v_d.before->'tables'->'floor_plan');
    perform public.configuration_lists_import(v_d.to_workspace_id, v_d.before->'tables', 'mirror', true);$n$),
    ('preview_deployment(uuid,uuid,text[])', $p$'details', to_jsonb\(v_keys\)\)$p$,
      $n$'details', to_jsonb(v_keys),
      -- each row with why it needs a look and in which fields; what stands on either side is not repeated here
      'items', coalesce((select jsonb_agg(i.value - 'before' - 'after' order by i.ordinality) from jsonb_array_elements(v_e->'items') with ordinality i), '[]'::jsonb))$n$),
    ('save_workspace_as_template(uuid,text,text,text,text,text[],text[])', $p$perform public\.configuration_text_check\(p_workspace_id, v_config \|\|$p$,
      $n$perform public.configuration_text_check(p_workspace_id, v_config || jsonb_build_object('floor_plan', v_plan) ||$n$),
    ('template_publication_rules()', $p$'units', jsonb_build_object\('allowed', true\),$p$,
      $n$'units', jsonb_build_object('allowed', true),
    'item_groups', jsonb_build_object('allowed', true, 'reason', 'without where the goods stand and what a till shows of them'),
    'item_variants', jsonb_build_object('allowed', true, 'reason', 'without where they stand and the codes on them'),
    'expense_categories', jsonb_build_object('allowed', true),
    'customer_groups', jsonb_build_object('allowed', true, 'reason', 'the groups only; who belongs to one stays'),
    'payment_terms', jsonb_build_object('allowed', true),
    'charge_codes', jsonb_build_object('allowed', true),
    'guest_passes', jsonb_build_object('allowed', true, 'reason', 'the offers only; the passes that were sold stay'),
    'session_settings', jsonb_build_object('allowed', true),
    'price_rules', jsonb_build_object('allowed', true, 'reason', 'without a price that was agreed for one teacher'),
    'space_rental', jsonb_build_object('allowed', true),$n$),
    ('template_local_needs(uuid)', $p$'slot', 'class_teacher', 'required', true, 'route', '/services'$p$,
      $n$'slot', 'class_teacher', 'required', true, 'route', '/sessions/timetable'$n$),
    ('template_local_needs(uuid)', $p$select jsonb_build_object\('slot', 'prices'.*?group by e->>'currency'\)$p$,
      $n$select jsonb_build_object('slot', 'prices', 'required', true, 'route', p.route, 'currency', e->>'currency',
                    'fields', jsonb_build_array(p.field), 'names', jsonb_agg(e->'name' order by e->>'name'))
             from (values ('services', '/services', 'tables.services[].price_cents'),
                          ('session_entitlement_products', '/sessions/products', 'tables.session_entitlement_products[].price_minor')) p(source, route, field),
                  jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->p.source, '[]'::jsonb)) e
            where e->>'currency' is not null group by p.route, p.field, e->>'currency')$n$)
    ) v(fn, pattern, new) loop
    v_def := pg_temp.place_replace(pg_get_functiondef(('public.' || v_p.fn)::regprocedure), v_p.pattern, v_p.new);
    if v_def is null then raise exception '1470: the place in % is not there exactly once: %', v_p.fn, left(v_p.pattern, 60) using errcode = 'DKG11'; end if;
    execute v_def;
  end loop;
end
$do$;

-- Stated in full, not at its places: an installation may keep the text of this older function with other line breaks.
-- What is new: what names a place waits for the plan, and the answer is kept with the application, because a business
-- created from a configuration is told only its id. Its four refusals say the same sentences, which released apps read,
-- and carry their codes now.
-- restates 0230: 4 of 107 lines change
CREATE OR REPLACE FUNCTION public.apply_workspace_template(p_workspace_id uuid, p_template_id uuid, p_groups text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_compat jsonb;
  v_selected text[];
  v_table_entities text[];
  v_snapshot jsonb;
  v_before jsonb;
  v_change_set jsonb;
  v_plan_result jsonb := null;
  v_tables jsonb := '{}'::jsonb;
  v_ws jsonb := '{}'::jsonb;
  v_entity jsonb;
  v_key text;
  v_imported jsonb;
  v_applied uuid;
  v_answer jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace applies a template' using errcode = 'DKN01';
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template' using errcode = 'DKN02', detail = 'template';
  end if;
  select * into v_tpl from public.workspace_templates where id = p_template_id;

  v_compat := public.template_compatibility(v_tpl, p_groups);
  if v_compat->>'status' = 'not_supported' then
    if v_compat->>'code' = 'empty' then
      raise exception '%', v_compat->>'reason' using errcode = 'DKN02', detail = 'template';
    end if;
    raise exception 'not supported: %', v_compat->>'reason' using errcode = 'DKN02', detail = 'template';
  end if;
  v_selected := array(select jsonb_array_elements_text(v_compat->'selected'));
  v_snapshot := public.template_snapshot(v_tpl, p_workspace_id);

  -- What the target held, and what this application changes. Reading them
  -- asks exportData; a delegate who may configure but not export still
  -- applies, and the record says the snapshot was not theirs to take.
  begin
    v_before := public.export_entities(p_workspace_id, v_selected);
    v_change_set := public.configuration_group_states(
      public.configuration_change_set(p_workspace_id, v_snapshot, v_selected, 'merge'));
  exception when others then
    v_before := jsonb_build_object('unavailable', sqlerrm);
    v_change_set := null;
  end;

  v_table_entities := array(select k from unnest(v_selected) k where k <> 'floor_plan');
  if cardinality(v_table_entities) > 0 then
    for v_entity in select value from jsonb_array_elements(public.deployable_entities()) loop
      if not (v_entity->>'key') = any (v_table_entities) then continue; end if;
      for v_key in select jsonb_array_elements_text(v_entity->'workspace_keys') loop
        if (v_snapshot->'workspace') ? v_key then
          v_ws := v_ws || jsonb_build_object(v_key, v_snapshot->'workspace'->v_key);
        end if;
      end loop;
      for v_key in select jsonb_array_elements_text(v_entity->'tables') loop
        if (v_snapshot->'tables') ? v_key then
          v_tables := v_tables || jsonb_build_object(v_key, v_snapshot->'tables'->v_key);
        end if;
      end loop;
    end loop;
    -- #4028: the template's prices and rates are its owner business's
    perform set_config('deskilo.choice_source', jsonb_build_object('source', 'saved_configuration', 'key', v_tpl.key,
      'name', v_tpl.name, 'version', v_tpl.template_version)::text, true);
    v_imported := public.import_workspace_configuration(p_workspace_id,
      jsonb_build_object('workspace', v_ws || coalesce(
        (select jsonb_build_object('currency_code', o.currency_code, 'country_code', o.country_code)
           from public.workspaces o where o.id = v_tpl.owner_workspace_id), '{}'::jsonb),
        'tables', v_tables, 'plan_follows', 'floor_plan' = any (v_selected)), 'merge');
    perform set_config('deskilo.choice_source', '', true);
  end if;

  if 'floor_plan' = any (v_selected) then
    v_plan_result := public.merge_floor_plan(p_workspace_id,
        public.template_priced_plan(v_tpl, p_workspace_id, v_snapshot->'tables'->'floor_plan'))
      || public.template_price_outcome(v_tpl, p_workspace_id);
    -- what names a place of the plan, now that the plan stands
    v_imported := coalesce(v_imported, '{}'::jsonb) || jsonb_build_object('refused', coalesce(v_imported->'refused', '[]'::jsonb)
      || public.configuration_lists_import(p_workspace_id, v_tables, 'merge', true));
  end if;

  insert into public.workspace_template_applications
    (workspace_id, template_id, template_key, template_version, schema_version,
     groups, entities, change_set, before, applied_by)
  values
    (p_workspace_id, v_tpl.id, v_tpl.key, v_tpl.template_version, v_tpl.schema_version,
     coalesce(p_groups, '{}'), v_selected, v_change_set, v_before, auth.uid())
  returning id into v_applied;

  v_answer := coalesce(v_plan_result, '{}'::jsonb)
         || jsonb_build_object('applied_entities', to_jsonb(v_selected),
                               'compatibility', v_compat->>'status',
                               'validation_blocked', public.template_blocked_validations(v_snapshot->'tables', v_selected),
                               'refused', coalesce(v_imported->'refused', '[]'::jsonb),
                               'reason', v_compat->'reason');
  -- kept with the application: a business created from a configuration is told only its id
  update public.workspace_template_applications set result = v_answer where id = v_applied;
  return v_answer;
end $function$;
revoke execute on function public.apply_workspace_template(uuid, uuid, text[]) from public, anon;

-- ── what the inspection of a saved configuration knows ──────────────────────────────────────────────────────────
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.charge_codes[].active', '{"entity":"charge_codes","type":"boolean","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].amount_minor', '{"entity":"charge_codes","type":"cents","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].auto', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].code', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].currency', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].free_from_minor', '{"entity":"charge_codes","type":"cents","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].label', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].row_key', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].vat_mode', '{"entity":"charge_codes","type":"text","portability":"literal","absent":"inherit","key":"code","process":"billingPayments"}'),
('tables.charge_codes[].vat_rate', '{"entity":"charge_codes","type":"text","portability":"reference","absent":"inherit","key":"code","bindings":["vat_rates.label"],"process":"billingPayments"}'),
('tables.customer_groups[].code', '{"entity":"customer_groups","type":"text","portability":"literal","absent":"inherit","key":"code","process":"membershipCommerce"}'),
('tables.customer_groups[].name', '{"entity":"customer_groups","type":"text","portability":"literal","absent":"inherit","key":"code","process":"membershipCommerce"}'),
('tables.customer_groups[].row_key', '{"entity":"customer_groups","type":"text","portability":"literal","absent":"inherit","key":"code","process":"membershipCommerce"}'),
('tables.expense_categories[].built_in', '{"entity":"expense_categories","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].code', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].country', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].deductible_percent', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].label', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].row_key', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].sort_order', '{"entity":"expense_categories","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.expense_categories[].vat_rate_percent', '{"entity":"expense_categories","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.guest_pass_offers[].active', '{"entity":"guest_passes","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].currency', '{"entity":"guest_passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].name', '{"entity":"guest_passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].price_cents', '{"entity":"guest_passes","type":"cents","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].row_key', '{"entity":"guest_passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].unit', '{"entity":"guest_passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.guest_pass_offers[].vat_rate', '{"entity":"guest_passes","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["vat_rates.label"],"process":"membershipCommerce"}'),
('tables.item_dimension_values[].active', '{"entity":"item_variants","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"operations"}'),
('tables.item_dimension_values[].dimension', '{"entity":"item_variants","type":"text","portability":"reference","absent":"inherit","key":"label","bindings":["item_dimensions.row_key"],"process":"operations"}'),
('tables.item_dimension_values[].label', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"label","process":"operations"}'),
('tables.item_dimension_values[].row_key', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"label","process":"operations"}'),
('tables.item_dimensions[].active', '{"entity":"item_variants","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_dimensions[].name', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_dimensions[].row_key', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].count_every_days', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].currency', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_purchase_factor_den', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_purchase_factor_num', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_purchase_unit', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_receive_factor_den', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_receive_factor_num', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_receive_unit', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_sale_factor_den', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_sale_factor_num', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_sale_price_cents', '{"entity":"item_groups","type":"cents","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].default_sale_unit', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].inventory_unit', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].min_age', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].name', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].parent', '{"entity":"item_groups","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["item_groups.row_key"],"process":"operations"}'),
('tables.item_groups[].price_rounding', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].purchase_vat_rate', '{"entity":"item_groups","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["vat_rates.label"],"process":"operations"}'),
('tables.item_groups[].reorder_point_default', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].reorder_quantity_default', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].row_key', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].shelf_life_days', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].sold_by_weight', '{"entity":"item_groups","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].supply_class', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].tag_mode', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].target_margin_bps', '{"entity":"item_groups","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].tracking', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_groups[].vat_rate', '{"entity":"item_groups","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["vat_rates.label"],"process":"operations"}'),
('tables.item_groups[].weight_basis', '{"entity":"item_groups","type":"text","portability":"literal","absent":"inherit","key":"name","process":"operations"}'),
('tables.item_units[].base', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].currency', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].default_purchase', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].default_sale', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].factor_den', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].factor_num', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].item', '{"entity":"services","type":"text","portability":"reference","absent":"inherit","key":"unit","bindings":["services.row_key"],"process":"membershipCommerce"}'),
('tables.item_units[].price_cents', '{"entity":"services","type":"cents","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].row_key', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_units[].unit', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"unit","process":"membershipCommerce"}'),
('tables.item_variants[].active', '{"entity":"item_variants","type":"boolean","portability":"literal","absent":"inherit","key":"row_key","process":"operations"}'),
('tables.item_variants[].currency', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"row_key","process":"operations"}'),
('tables.item_variants[].item', '{"entity":"item_variants","type":"text","portability":"reference","absent":"inherit","key":"row_key","bindings":["services.row_key"],"process":"operations"}'),
('tables.item_variants[].price_cents', '{"entity":"item_variants","type":"cents","portability":"literal","absent":"inherit","key":"row_key","process":"operations"}'),
('tables.item_variants[].row_key', '{"entity":"item_variants","type":"text","portability":"literal","absent":"inherit","key":"row_key","process":"operations"}'),
('tables.item_variants[].values', '{"entity":"item_variants","type":"list","portability":"reference","absent":"inherit","key":"row_key","bindings":["item_dimension_values.row_key"],"process":"operations"}'),
('tables.payment_term_profiles[].built_in', '{"entity":"payment_terms","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].clauses', '{"entity":"payment_terms","type":"map","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].code', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].currency', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].discount_days', '{"entity":"payment_terms","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].discount_percent', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].due_days', '{"entity":"payment_terms","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].end_of_month', '{"entity":"payment_terms","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].is_default', '{"entity":"payment_terms","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].label', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].late_penalty_rate', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].recovery_indemnity_minor', '{"entity":"payment_terms","type":"cents","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].row_key', '{"entity":"payment_terms","type":"text","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.payment_term_profiles[].sort_order', '{"entity":"payment_terms","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"billingPayments"}'),
('tables.price_rule_fallbacks[].place', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_fallbacks[].row_key', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].active', '{"entity":"price_rules","type":"boolean","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].class_room', '{"entity":"price_rules","type":"text","portability":"reference","absent":"inherit","key":"place","bindings":["session_rooms.row_key"],"process":"membershipCommerce"}'),
('tables.price_rule_lines[].currency', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].from_units', '{"entity":"price_rules","type":"integer","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].mode', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].place', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].price_minor', '{"entity":"price_rules","type":"cents","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].product', '{"entity":"price_rules","type":"text","portability":"reference","absent":"inherit","key":"place","bindings":["session_entitlement_products.row_key"],"process":"membershipCommerce"}'),
('tables.price_rule_lines[].row_key', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].to_units', '{"entity":"price_rules","type":"integer","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.price_rule_lines[].unit', '{"entity":"price_rules","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.services[].group', '{"entity":"services","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["item_groups.row_key"],"process":"membershipCommerce"}'),
('tables.services[].inventory_unit', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_settings[].generate_weeks_ahead', '{"entity":"session_settings","type":"integer","portability":"literal","absent":"inherit","key":"generate_weeks_ahead","process":"operations"}'),
('tables.space_rental_fees[].currency', '{"entity":"space_rental","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.space_rental_fees[].fee_cents', '{"entity":"space_rental","type":"cents","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.space_rental_fees[].place', '{"entity":"space_rental","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.space_rental_fees[].row_key', '{"entity":"space_rental","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.space_rental_fees[].unit', '{"entity":"space_rental","type":"text","portability":"literal","absent":"inherit","key":"place","process":"membershipCommerce"}'),
('tables.unit_conversions[].factor_den', '{"entity":"units","type":"integer","portability":"literal","absent":"inherit","key":"from_unit","process":"operations"}'),
('tables.unit_conversions[].factor_num', '{"entity":"units","type":"integer","portability":"literal","absent":"inherit","key":"from_unit","process":"operations"}'),
('tables.unit_conversions[].from_unit', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"from_unit","process":"operations"}'),
('tables.unit_conversions[].row_key', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"from_unit","process":"operations"}'),
('tables.unit_conversions[].to_unit', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"from_unit","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1470);
