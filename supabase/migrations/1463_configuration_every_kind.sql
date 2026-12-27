-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A saved configuration, a deployment and a configuration file carry everything a business sets up: its kinds, its
-- activities, its rooms for classes, the whole of a service, its passes, its own units and its settings. One list
-- (configuration_row_spec) says which columns of which table travel; export, preview and import read it, so they
-- cannot disagree. A person, a sale, a counter and an amount in another currency never travel.

-- ── which local row came from which arriving one ─────────────────────────────────────────────────────────────────
create table if not exists public.configuration_row_origins (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  row_table text not null check (row_table ~ '^[a-z_]{1,63}$'),
  row_key text not null check (row_key ~ '^r[0-9a-f]{32}$'),
  row_id uuid not null,
  brought boolean not null,
  applied jsonb not null default '{}'::jsonb,
  primary key (workspace_id, row_table, row_key)
);
comment on table public.configuration_row_origins is
  'Which row of this business an arriving configuration row became. brought: the configuration made it (false: an equal row was already here and is only referred to). applied: the values as they arrived, to tell a change made here from a newer version. Written by configuration_rows_import only.';
select public.ensure_system_columns('configuration_row_origins');
select public.ensure_table_guards('public.configuration_row_origins', array['manageConfiguration'], null);
revoke all on table public.configuration_row_origins from public, anon;
revoke insert, update, delete, truncate on table public.configuration_row_origins from authenticated;

-- ── the list ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The tables whose rows travel by key, in the order they are written: a row refers only to rows of a table before it.
create or replace function public.configuration_row_spec()
returns jsonb language sql immutable set search_path to 'public' as $function$
  select $json$[
    {"table":"workspace_units","entity":"units","name":"code","gone":"archived",
     "columns":["code","label","dimension","factor_num","factor_den","un_ece_code","sort_order"]},
    {"table":"session_rooms","entity":"class_rooms","name":"name","gone":"retired_at",
     "columns":["name","kind","capacity","reserve_own_work","reserve_from_minute","reserve_until_minute",
       "reserve_ahead_days","reserve_notice_minutes","reserve_min_minutes","reserve_max_minutes","reserve_cancel_hours",
       "reserve_approval"]},
    {"table":"service_categories","entity":"activities","name":"label","gone":"retired_at",
     "columns":["label","sort_order","variant","words","session_opens_days","session_closes_minutes",
       "session_cancel_hours","session_late_cost","session_no_show_cost","session_min_participants","session_max_places",
       "session_waiting_list","session_promote_until_minutes"]},
    {"table":"services","entity":"services","name":"name","price":"price_cents",
     "columns":["name","price_cents","active","stock","stockable","supply_class","description","duration_minutes",
       "sort_order","purchasable","sellable","min_age","offered_as","usual_capacity","level","room_kind","delivery",
       "session_opens_days","session_closes_minutes","session_cancel_hours","session_late_cost","session_no_show_cost",
       "session_min_participants","session_max_places","session_waiting_list","session_promote_until_minutes",
       "session_buffer_before_minutes","session_buffer_after_minutes","session_step_minutes","session_deposit_percent",
       "session_join","offer_unit","offer_resource","offer_party_size","offer_eligibility","offer_fees_cents"]},
    {"table":"session_entitlement_products","entity":"passes","name":"name","price":"price_minor",
     "columns":["name","kind","sessions","quota_period","quota","validity_days","price_minor","active","unit",
       "covers","validity_rule","validity_months","quota_basis","share_pct","fee_rule"]}
  ]$json$::jsonb;
$function$;

-- The name a row carries in a configuration: a digest of two random ids, the same at every save. The ids cannot be
-- worked out from it, and it says nothing to another business.
create or replace function public.configuration_row_key(p_table text, p_workspace_id uuid, p_id uuid)
returns text language sql immutable set search_path to 'public' as $function$
  select 'r' || left(encode(sha256(convert_to('configuration-row:' || p_table || ':' || p_workspace_id || ':' || p_id, 'UTF8')), 'hex'), 32);
$function$;

-- Whether these rows carry keys, an empty list included; a file written before they did is read the way it always was.
create or replace function public.configuration_rows_keyed(p_rows jsonb)
returns boolean language sql immutable set search_path to 'public' as $function$
  select case when jsonb_typeof(p_rows) = 'array'
    then not exists (select 1 from jsonb_array_elements(p_rows) e where coalesce(e.value->>'row_key', '') !~ '^r[0-9a-f]{32}$')
    else false end;
$function$;

-- One local row as a configuration states it: the columns of the list, and every reference by the key of its row.
create or replace function public.configuration_row_out(p_workspace_id uuid, p_table text, p_data jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_spec jsonb;
  v_out jsonb;
  v_currency text;
begin
  select e.value into v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  select jsonb_object_agg(c, p_data->c) into v_out from jsonb_array_elements_text(v_spec->'columns') c;
  v_out := v_out || jsonb_build_object('row_key', public.configuration_row_key(p_table, p_workspace_id, (p_data->>'id')::uuid));
  if v_spec ? 'price' then
    select currency_code into v_currency from public.workspaces where id = p_workspace_id;
    v_out := v_out || jsonb_build_object('currency', v_currency);
  end if;
  if p_table = 'service_categories' then
    v_out := v_out || jsonb_build_object('code', p_data->'code', 'built_in', p_data->'built_in', 'rooms',
      coalesce((select jsonb_agg(k order by k) from (
        select public.configuration_row_key('session_rooms', p_workspace_id, r.room_id) as k
          from public.service_category_rooms r join public.session_rooms s on s.id = r.room_id and s.retired_at is null
         where r.category_id = (p_data->>'id')::uuid and r.workspace_id = p_workspace_id) x), '[]'::jsonb));
  elsif p_table = 'services' then
    v_out := v_out || jsonb_build_object(
      'vat_rate', (select r.label from public.vat_rates r where r.id = (p_data->>'vat_rate_id')::uuid),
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
$function$;

-- The local row with this id as a configuration states it; null when the business has none.
create or replace function public.configuration_row_local(p_workspace_id uuid, p_table text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_data jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then return null; end if;
  execute format('select to_jsonb(t) from public.%I t where t.workspace_id = $1 and t.id = $2', p_table) into v_data using p_workspace_id, p_id;
  return case when v_data is not null then public.configuration_row_out(p_workspace_id, p_table, v_data) end;
end;
$function$;

-- The rows of one table that travel: nothing retired, and of what every business is given only what is used or changed.
create or replace function public.configuration_rows_export(p_workspace_id uuid, p_table text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_out jsonb; v_where text; v_name text;
begin
  select e.value->>'name' into v_name from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  v_where := case p_table
    when 'workspace_units' then 'not t.built_in and not t.archived'
    when 'session_rooms' then 't.retired_at is null'
    when 'service_categories' then $w$t.retired_at is null and (not t.built_in or t.label <> '' or t.words <> '{}'::jsonb
      or num_nonnulls(t.session_opens_days, t.session_closes_minutes, t.session_cancel_hours, t.session_late_cost, t.session_no_show_cost,
           t.session_min_participants, t.session_max_places, t.session_waiting_list, t.session_promote_until_minutes) > 0
      or exists (select 1 from public.services s where s.category_id = t.id)
      or exists (select 1 from public.service_category_rooms r where r.category_id = t.id)
      or exists (select 1 from public.session_entitlement_products p where p.workspace_id = t.workspace_id and t.id = any (p.category_ids)))$w$
    when 'session_entitlement_products' then 't.legacy is null'
    else 'true' end;
  execute format('select jsonb_agg(public.configuration_row_out($1, %L, to_jsonb(t)) order by t.%I, t.id) from public.%I t where t.workspace_id = $1 and (%s)',
    p_table, v_name, p_table, v_where) into v_out using p_workspace_id;
  return coalesce(v_out, '[]'::jsonb);
end;
$function$;

-- The local row a key stands for: the one it became here, or this business's own when the configuration came from it.
create or replace function public.configuration_row_find(p_workspace_id uuid, p_table text, p_key text)
returns uuid language plpgsql stable security definer set search_path to 'public' as $function$
declare v_id uuid;
begin
  if p_key is null or not exists (select 1 from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then return null; end if;
  execute format('select t.id from public.configuration_row_origins o join public.%I t on t.id = o.row_id and t.workspace_id = o.workspace_id
    where o.workspace_id = $1 and o.row_table = %L and o.row_key = $2', p_table, p_table) into v_id using p_workspace_id, p_key;
  if v_id is null then
    execute format('select t.id from public.%I t where t.workspace_id = $1 and public.configuration_row_key(%L, $1, t.id) = $2', p_table, p_table)
      into v_id using p_workspace_id, p_key;
  end if;
  return v_id;
end;
$function$;

-- An arriving row in the words of this business: references by its own keys, and without what it cannot take: an
-- amount of another currency, a tax rate it does not have, a stock it counts itself. missing names what fell away.
create or replace function public.configuration_row_here(p_workspace_id uuid, p_table text, p_row jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_row jsonb := p_row - 'row_key';
  v_missing text[] := '{}';
  v_ref record;
  v_k text; v_id uuid; v_keys jsonb;
begin
  if p_table in ('services', 'session_entitlement_products') then
    if upper(coalesce(v_row->>'currency', '')) is distinct from (select upper(currency_code) from public.workspaces where id = p_workspace_id) then
      if num_nonnulls(v_row->>'price_cents', v_row->>'price_minor', v_row->>'currency') > 0 then v_missing := v_missing || 'price'::text; end if;
      v_row := v_row - 'price_cents' - 'price_minor' - 'offer_fees_cents';
    end if;
    -- a price nobody stated is not a price of nothing
    if num_nonnulls(v_row->>'price_cents', v_row->>'price_minor') = 0 then
      v_row := v_row - 'price_cents' - 'price_minor';
      if not 'price' = any (v_missing) then v_missing := v_missing || 'no_price'::text; end if;
    end if;
    v_row := v_row - 'currency';
  end if;
  if p_table = 'services' then
    if public.stock_initialized(p_workspace_id) then v_row := v_row - 'stock'; end if;
    if v_row->>'vat_rate' is not null and not exists (select 1 from public.vat_rates r
         where r.workspace_id = p_workspace_id and r.label = v_row->>'vat_rate' and r.active) then
      v_row := v_row - 'vat_rate'; v_missing := v_missing || 'vat_rate'::text;
    end if;
  end if;
  -- what a pass covers may name rows by id; such a restriction cannot be kept, so the pass waits to be looked at
  if p_table = 'session_entitlement_products' and coalesce(v_row->>'covers', '') ~* '[0-9a-f]{8}-[0-9a-f]{4}-' then
    v_row := v_row - 'covers'; v_missing := v_missing || 'covers'::text;
  end if;
  for v_ref in select * from (values ('service_categories', 'rooms', 'session_rooms'), ('services', 'activity', 'service_categories'),
      ('session_entitlement_products', 'activities', 'service_categories'), ('session_entitlement_products', 'service', 'services')) r(t, f, target)
      where r.t = p_table and v_row ? r.f loop
    if jsonb_typeof(v_row->v_ref.f) = 'array' then
      v_keys := '[]'::jsonb;
      for v_k in select jsonb_array_elements_text(v_row->v_ref.f) loop
        v_id := public.configuration_row_find(p_workspace_id, v_ref.target, v_k);
        if v_id is null then v_missing := v_missing || v_ref.f;
        else v_keys := v_keys || to_jsonb(public.configuration_row_key(v_ref.target, p_workspace_id, v_id)); end if;
      end loop;
      v_row := jsonb_set(v_row, array[v_ref.f], coalesce((select jsonb_agg(distinct k order by k) from jsonb_array_elements_text(v_keys) k), '[]'::jsonb));
    elsif jsonb_typeof(v_row->v_ref.f) = 'string' then
      v_id := public.configuration_row_find(p_workspace_id, v_ref.target, v_row->>v_ref.f);
      if v_id is null then
        v_row := v_row - v_ref.f; v_missing := v_missing || v_ref.f;
      else
        v_row := jsonb_set(v_row, array[v_ref.f], to_jsonb(public.configuration_row_key(v_ref.target, p_workspace_id, v_id)));
      end if;
    end if;
  end loop;
  return jsonb_build_object('row', v_row, 'missing', to_jsonb(array(select distinct m from unnest(v_missing) m order by m)));
end;
$function$;

-- What happens to one arriving row, for the preview and for the import alike. op: add, change, same or clash. A value
-- changed here stays; when the newer version changes it too, it is named in kept and stays as it is here. p_taken: the
-- local rows that other rows of the same arrival already stand for; none of them is taken a second time.
create or replace function public.configuration_row_decide(p_workspace_id uuid, p_table text, p_row jsonb, p_mode text, p_taken uuid[] default '{}')
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_spec jsonb; v_here jsonb; v_in jsonb; v_id uuid; v_named uuid; v_origin public.configuration_row_origins;
  v_local jsonb; v_set jsonb := '{}'::jsonb; v_kept text[] := '{}'; v_f text; v_equal boolean; v_brought boolean := true;
  v_sql text; v_missing jsonb; v_unpriced boolean; v_unbound boolean; v_keyed boolean;
begin
  select e.value into v_spec from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  v_here := public.configuration_row_here(p_workspace_id, p_table, p_row);
  v_missing := v_here->'missing';
  -- an offer without its price would be given away, and a pass that lost a restriction would cover more than it was
  -- sold for: neither is ever switched on by a configuration
  v_unpriced := v_spec ? 'price' and v_missing ?| array['price', 'no_price'];
  v_unbound := p_table = 'session_entitlement_products' and v_missing ?| array['activities', 'covers', 'service'];
  v_in := (v_here->'row') - 'code' - 'built_in';
  if p_table = 'workspace_units' then v_in := v_here->'row'; end if;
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
$function$;

-- Writes the decided values of one row and returns its id. Only columns of the list are ever written.
create or replace function public.configuration_row_write(p_workspace_id uuid, p_table text, p_id uuid, p_set jsonb, p_row jsonb)
returns uuid language plpgsql security definer set search_path to 'public' as $function$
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
    if p_table = 'session_entitlement_products' then
      v_set := v_set || jsonb_build_object('currency', (select currency_code from public.workspaces where id = p_workspace_id));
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
$function$;

-- ── kinds and settings ───────────────────────────────────────────────────────────────────────────────────────────
-- Whether a setting travels. No text one (it may hold an id or a reference), no amount (it has no currency of its
-- own), and nothing that is the law's, the installation's, a till's or a matter of security. A new area stays.
create or replace function public.configuration_setting_travels(p_key text)
returns boolean language sql stable set search_path to 'public' as $function$
  select exists (select 1 from public.setting_definitions d where d.key = p_key and 'workspace' = any (d.scopes) and d.editable and d.type <> 'text'
    and split_part(d.key, '.', 1) = any (array['booking', 'calendar', 'dunning', 'menu', 'messaging', 'project', 'quotes', 'sales', 'sessions', 'stock'])
    and d.key !~ '(_minor|_units|_unit)$');
$function$;

-- What the business itself set, by the key of the setting; a value it never chose is not stated.
create or replace function public.configuration_settings_export(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select coalesce(jsonb_agg(jsonb_build_object('key', s.key, 'value', s.value) order by s.key), '[]'::jsonb)
    from public.setting_values s
   where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.valid_to is null and public.configuration_setting_travels(s.key);
$function$;

-- Writes the arriving kinds and settings and returns what stayed out. Each setting asks the permission it always asks.
create or replace function public.configuration_settings_import(p_workspace_id uuid, p_ws jsonb, p_rows jsonb, p_mode text)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_code text; v_kind text := nullif(p_ws->>'business_kind', '');
  v_own text := public.setting_value(p_workspace_id, 'business.kind') #>> '{}'; d public.setting_definitions;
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
        update public.setting_values s set valid_to = now()
         where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.key = d.key and s.valid_to is null;
      else
        v_out := v_out || jsonb_build_object('entity', 'business_settings', 'code', 'permission', 'name', d.key, 'reason', 'the setting stays as it is here');
      end if;
    end loop;
  end if;
  return v_out;
end;
$function$;

-- ── the answers of the setup ─────────────────────────────────────────────────────────────────────────────────────
-- What was said in the setup of a business, as a list of one; empty without any. An assumption and an open question are
-- no answer, and who answered and when stays here.
create or replace function public.configuration_setup_export(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('answers', x.answers, 'levels', x.levels, 'catalogue_version', x.catalogue_version))), '[]'::jsonb)
    from (select j.catalogue_version,
                 (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(j.answers) a(k, v)
                   where k <> all (coalesce(j.undecided_answers, '{}')) and coalesce(j.answer_sources->>k, '') <> 'inferred') as answers,
                 (select coalesce(jsonb_object_agg(k, v), '{}'::jsonb) from jsonb_each(j.levels) l(k, v)
                   where coalesce(j.level_sources->>k, '') <> 'inferred') as levels
            from public.workspace_setup_journeys j where j.workspace_id = p_workspace_id) x
   where x.answers <> '{}'::jsonb or x.levels <> '{}'::jsonb;
$function$;

-- What the arriving answers would do here, as the one item of the preview, or an empty list. A business that answered
-- for itself, or changed what a configuration brought, keeps its answers: the item says kept_here. Whether it did is
-- read here for every caller; the answers themselves are in the item only for a caller who may read them. Refuses a
-- value that is no yes or no and no level, so no text can stand in an answer.
create or replace function public.configuration_setup_items(p_workspace_id uuid, p_rows jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_in jsonb; v_local jsonb := public.configuration_setup_export(p_workspace_id)->0; j public.workspace_setup_journeys; v_own boolean;
  v_reads boolean := public.has_permission(p_workspace_id, 'manageConfiguration');
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then return '[]'::jsonb; end if;
  v_in := jsonb_build_object('answers', coalesce(p_rows->0->'answers', '{}'::jsonb), 'levels', coalesce(p_rows->0->'levels', '{}'::jsonb));
  if jsonb_array_length(p_rows) > 1 or jsonb_typeof(v_in->'answers') <> 'object' or jsonb_typeof(v_in->'levels') <> 'object'
     or coalesce(p_rows->0->>'catalogue_version', '1') !~ '^[1-9][0-9]{0,5}$' then
    perform public.refuse('DKG11', '{"field": "workspace_setup_journeys"}'::jsonb, 'the answers of a setup are one row of answers and levels');
  end if;
  if exists (select 1 from jsonb_each(v_in->'answers') a where jsonb_typeof(a.value) <> 'boolean' or a.key !~ '^[a-z][a-z_]{0,62}$')
     or exists (select 1 from jsonb_each(v_in->'levels') l where jsonb_typeof(l.value) <> 'string' or l.key !~ '^[a-z][a-z_]{0,62}$' or (l.value #>> '{}') !~ '^[a-z][a-z_]{0,62}$') then
    perform public.refuse('DKG11', '{"field": "workspace_setup_journeys"}'::jsonb, 'an answer of the setup is yes or no, and a level is its name');
  end if;
  -- without the right to read them, not even that the arriving answers are the ones of here is said
  if v_in = '{"answers": {}, "levels": {}}'::jsonb or v_reads and v_in = v_local - 'catalogue_version' then return '[]'::jsonb; end if;
  select * into j from public.workspace_setup_journeys where workspace_id = p_workspace_id;
  v_own := found and (j.answers <> '{}'::jsonb or j.levels <> '{}'::jsonb) and not exists (
    select 1 from public.configuration_row_origins o where o.workspace_id = p_workspace_id and o.row_table = 'workspace_setup_journeys' and o.row_id = j.id
       and o.applied = jsonb_build_object('answers', j.answers, 'levels', j.levels, 'answer_sources', j.answer_sources, 'level_sources', j.level_sources));
  return jsonb_build_array(jsonb_build_object('scope', 'row', 'op', case when v_local is null and not v_own then 'add' else 'change' end, 'key', 'setup_answers',
    'before', case when v_reads then v_local end, 'after', case when not v_own then p_rows->0 when v_reads then v_local end, 'attention', v_own)
    || case when v_own then '{"reason": "kept_here"}'::jsonb else '{}'::jsonb end);
end;
$function$;

-- Writes the arriving answers as earlier ones, which the setup shows again to be confirmed, and returns what stayed out.
create or replace function public.configuration_setup_import(p_workspace_id uuid, p_rows jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_item jsonb := public.configuration_setup_items(p_workspace_id, p_rows)->0; j public.workspace_setup_journeys; v_code text;
begin
  if v_item is null then return '[]'::jsonb; end if;
  v_code := case when v_item->>'reason' = 'kept_here' then 'kept_here'
                 when not public.has_permission(p_workspace_id, 'manageConfiguration') then 'permission' end;
  if v_code is not null then
    return jsonb_build_array(jsonb_build_object('entity', 'setup_answers', 'code', v_code, 'name', 'setup_answers', 'reason', 'the answers of the setup stay as they are here'));
  end if;
  insert into public.workspace_setup_journeys as w (workspace_id, answers, levels, answer_sources, level_sources, undecided_answers, catalogue_version, updated_by)
  select p_workspace_id, a, l, (select coalesce(jsonb_object_agg(k, 'earlier'), '{}'::jsonb) from jsonb_object_keys(a) k),
         (select coalesce(jsonb_object_agg(k, 'earlier'), '{}'::jsonb) from jsonb_object_keys(l) k), '{}', (v_item->'after'->>'catalogue_version')::int, auth.uid()
    from (select coalesce(v_item->'after'->'answers', '{}'::jsonb) as a, coalesce(v_item->'after'->'levels', '{}'::jsonb) as l) x
  on conflict on constraint workspace_setup_journeys_key do update
    set answers = excluded.answers, levels = excluded.levels, answer_sources = excluded.answer_sources, level_sources = excluded.level_sources,
        undecided_answers = excluded.undecided_answers, catalogue_version = excluded.catalogue_version, version = w.version + 1,
        last_request_id = null, updated_by = excluded.updated_by, updated_at = now()
  returning * into j;
  insert into public.configuration_row_origins (workspace_id, row_table, row_key, row_id, brought, applied)
  values (p_workspace_id, 'workspace_setup_journeys', public.configuration_row_key('workspace_setup_journeys', p_workspace_id, p_workspace_id), j.id, true,
          jsonb_build_object('answers', j.answers, 'levels', j.levels, 'answer_sources', j.answer_sources, 'level_sources', j.level_sources))
  on conflict (workspace_id, row_table, row_key) do update set row_id = excluded.row_id, applied = excluded.applied;
  return '[]'::jsonb;
end;
$function$;

-- ── import and preview of the rows ───────────────────────────────────────────────────────────────────────────────
-- The local rows that the keys of an arriving list already stand for.
create or replace function public.configuration_rows_taken(p_workspace_id uuid, p_table text, p_rows jsonb)
returns uuid[] language sql stable security definer set search_path to 'public' as $function$
  select coalesce(array_agg(x.id) filter (where x.id is not null), '{}')
    from (select public.configuration_row_find(p_workspace_id, p_table, e.value->>'row_key') as id from jsonb_array_elements(p_rows) e) x;
$function$;

-- Writes every keyed table of a configuration, the kinds, the settings and the answers of the setup; returns what was left out, each with its code.
create or replace function public.configuration_rows_import(p_workspace_id uuid, p_ws jsonb, p_tables jsonb, p_mode text)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_out jsonb; v_spec jsonb; v_table text; v_row jsonb; v_d jsonb; v_id uuid; v_name text; v_m text; v_seen uuid[]; v_taken uuid[];
begin
  v_out := public.configuration_settings_import(p_workspace_id, p_ws, p_tables->'business_settings', p_mode)
    || public.configuration_setup_import(p_workspace_id, p_tables->'workspace_setup_journeys');
  for v_spec in select value from jsonb_array_elements(public.configuration_row_spec()) loop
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
    for v_row in select value from jsonb_array_elements(p_tables->v_table) loop
      v_d := public.configuration_row_decide(p_workspace_id, v_table, v_row, p_mode, v_taken);
      v_name := v_row->>(v_spec->>'name'); v_id := (v_d->>'id')::uuid;
      if v_d->>'op' in ('add', 'change') then
        v_id := public.configuration_row_write(p_workspace_id, v_table, v_id, v_d->'set', v_row);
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
        continue when v_d->>'op' = 'clash' or v_d->>'op' <> 'add' and v_m not in ('price', 'no_price', 'activities', 'covers', 'service');
        v_out := v_out || jsonb_build_object('entity', v_spec->>'entity', 'code', case v_m when 'price' then 'currency' when 'no_price' then 'price' when 'vat_rate' then 'vat_rate' else 'unlinked' end,
          'name', v_name, 'field', case v_m when 'no_price' then 'price' else v_m end, 'reason', case v_m when 'price' then format('the configuration is priced in %s and this business in %s; give it a price here', v_row->>'currency',
              (select currency_code from public.workspaces where id = p_workspace_id))
            when 'no_price' then 'the configuration states no price; give it one here'
            when 'vat_rate' then 'this business has no such tax rate' else 'what it refers to did not arrive; choose it here' end);
      end loop;
    end loop;
    -- a source priced in another currency says nothing about which offers of this business still stand
    if p_mode = 'mirror' and v_table in ('services', 'session_entitlement_products')
       and not exists (select 1 from jsonb_array_elements(p_tables->v_table) e
                        where public.configuration_row_here(p_workspace_id, v_table, e.value)->'missing' ? 'price') then
      execute format('update public.%I t set active = false where t.workspace_id = $1 and t.active and t.id <> all ($2)%s', v_table,
        case v_table when 'services' then '' else ' and t.legacy is null' end) using p_workspace_id, v_seen;
    end if;
  end loop;
  return v_out;
end;
$function$;

-- What the import would do with the rows of one table, as items of the change set.
create or replace function public.configuration_rows_items(p_workspace_id uuid, p_table text, p_rows jsonb, p_mode text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_out jsonb := '[]'::jsonb; v_row jsonb; v_d jsonb; v_name text; v_seen uuid[] := '{}'; v_r record;
  v_taken uuid[] := public.configuration_rows_taken(p_workspace_id, p_table, p_rows);
begin
  select e.value->>'name' into v_name from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table;
  for v_row in select value from jsonb_array_elements(p_rows) loop
    v_d := public.configuration_row_decide(p_workspace_id, p_table, v_row, p_mode, v_taken);
    if v_d->>'id' is not null then v_seen := v_seen || (v_d->>'id')::uuid; v_taken := v_taken || (v_d->>'id')::uuid; end if;
    if v_d->>'op' <> 'same' or jsonb_array_length(v_d->'kept') > 0 then
      v_out := v_out || (jsonb_build_object('scope', 'row', 'op', case when v_d->>'op' = 'add' then 'add' else 'change' end,
        'key', coalesce(nullif(v_row->>v_name, ''), v_row->>'code'), 'before', v_d->'local', 'after', coalesce(v_d->'local', '{}'::jsonb) || (v_d->'set'),
        'attention', v_d->>'op' = 'clash' or jsonb_array_length(v_d->'kept') > 0)
        || case when v_d->>'op' = 'clash' then '{"reason": "clash"}'::jsonb
                when jsonb_array_length(v_d->'kept') > 0 then jsonb_build_object('reason', 'changed_here', 'fields', v_d->'kept') else '{}'::jsonb end);
    end if;
  end loop;
  if p_mode = 'mirror' and p_table in ('services', 'session_entitlement_products')
     and not exists (select 1 from jsonb_array_elements(p_rows) e where public.configuration_row_here(p_workspace_id, p_table, e.value)->'missing' ? 'price') then
    for v_r in execute format('select t.name, public.configuration_row_out($1, %L, to_jsonb(t)) as data from public.%I t where t.workspace_id = $1 and t.active and t.id <> all ($2)%s order by t.name',
        p_table, p_table, case p_table when 'services' then '' else ' and t.legacy is null' end) using p_workspace_id, v_seen loop
      v_out := v_out || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_r.name, 'before', v_r.data, 'after', null, 'attention', false);
    end loop;
  end if;
  return v_out;
end;
$function$;

-- What stays of a table the currency fence takes out: keyed rows without their amounts; nothing of the others, and an
-- empty list says nothing about offers priced otherwise.
create or replace function public.configuration_rows_fence(p_tables jsonb, p_table text)
returns jsonb language sql immutable set search_path to 'public' as $function$
  select case when public.configuration_rows_keyed(p_tables->p_table) and p_tables->p_table <> '[]'::jsonb
    then jsonb_set(p_tables, array[p_table], (select jsonb_agg(e.value - 'price_cents' - 'price_minor' - 'offer_fees_cents' order by e.ordinality)
                                                from jsonb_array_elements(p_tables->p_table) with ordinality e))
    else p_tables - p_table end;
$function$;

-- Refuses to save a configuration whose rows, name or description name a person (a member or a teacher, as a word of its
-- own) or carry an address, a number or an account of the source.
create or replace function public.configuration_text_check(p_workspace_id uuid, p_config jsonb)
returns void language plpgsql stable security definer set search_path to 'public' as $function$
declare v_r record; v_needles text[]; v_low text;
begin
  select array(
    select distinct lower(btrim(n)) from public.workspaces w, unnest(array[w.street, w.address, w.legal_id, w.vat_id, w.whatsapp_group, w.invite_code,
        w.payment_instructions->>'iban']) n where w.id = p_workspace_id and char_length(btrim(coalesce(n, ''))) >= 4
    union
    select distinct lower(btrim(t.display_name)) from public.session_practitioners t where t.workspace_id = p_workspace_id and char_length(btrim(t.display_name)) >= 4
    union
    select distinct lower(btrim(v)) from public.members m left join public.profiles p on p.id = m.user_id left join auth.users u on u.id = m.user_id,
      lateral unnest(array[m.managed_name, p.display_name, u.email::text]) v
     where m.workspace_id = p_workspace_id and char_length(btrim(coalesce(v, ''))) >= 4) into v_needles;
  -- as patterns: the letters around it end the word; the accented ones are named, because not every database knows them
  v_needles := array(select '(^|[^[:alnum:]À-ɏ])' || regexp_replace(n, '([^[:alnum:]\sÀ-ɏ])', '\\\1', 'g') || '($|[^[:alnum:]À-ɏ])' from unnest(v_needles) n);
  -- each text as it is written, never the JSON around it: there a line break is a letter, and hides the word after it
  for v_r in select s.value->>'entity' as entity, s.value->>'table' as tab, f.key as field, x.txt
               from jsonb_array_elements(public.configuration_row_spec()) s,
                    jsonb_array_elements(coalesce(p_config->'tables'->(s.value->>'table'), '[]'::jsonb)) r, jsonb_each(r.value) f,
                    lateral (select v.value #>> '{}' from jsonb_path_query(f.value, 'strict $.**') v(value) where jsonb_typeof(v.value) = 'string'
                             union all
                             select k from jsonb_path_query(f.value, 'strict $.**') o(value),
                                    jsonb_object_keys(case when jsonb_typeof(o.value) = 'object' then o.value else '{}'::jsonb end) k) x(txt)
              where f.key not in ('row_key', 'activity', 'service', 'activities', 'rooms')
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

revoke execute on function public.configuration_row_spec() from public, anon, authenticated;
revoke execute on function public.configuration_row_key(text,uuid,uuid) from public, anon, authenticated;
revoke execute on function public.configuration_rows_keyed(jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_row_out(uuid,text,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_row_local(uuid,text,uuid) from public, anon, authenticated;
revoke execute on function public.configuration_rows_export(uuid,text) from public, anon, authenticated;
revoke execute on function public.configuration_row_find(uuid,text,text) from public, anon, authenticated;
revoke execute on function public.configuration_row_here(uuid,text,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_row_decide(uuid,text,jsonb,text,uuid[]) from public, anon, authenticated;
revoke execute on function public.configuration_row_write(uuid,text,uuid,jsonb,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_setting_travels(text) from public, anon, authenticated;
revoke execute on function public.configuration_settings_export(uuid) from public, anon, authenticated;
revoke execute on function public.configuration_settings_import(uuid,jsonb,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_setup_export(uuid) from public, anon, authenticated;
revoke execute on function public.configuration_setup_items(uuid,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_setup_import(uuid,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_rows_taken(uuid,text,jsonb) from public, anon, authenticated;
revoke execute on function public.configuration_rows_import(uuid,jsonb,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_rows_items(uuid,text,jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_rows_fence(jsonb,text) from public, anon, authenticated;
revoke execute on function public.configuration_text_check(uuid,jsonb) from public, anon, authenticated;

-- ── the functions that exist take the new parts in ───────────────────────────────────────────────────────────────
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
    ('deployable_entities()', $p$jsonb_build_object\('key',\s*'features',$p$,
      $n$jsonb_build_object('key', 'business_kinds', 'kind', 'configuration', 'requires', '[]'::jsonb,
      'merge_policy', 'replace_setting', 'group', 'roles_access',
      'workspace_keys', '["business_kind","business_more_kinds"]'::jsonb, 'tables', '[]'::jsonb),
    jsonb_build_object('key', 'setup_answers', 'kind', 'configuration', 'requires', '[]'::jsonb,
      'merge_policy', 'replace_setting', 'group', 'roles_access',
      'workspace_keys', '[]'::jsonb, 'tables', '["workspace_setup_journeys"]'::jsonb),
    jsonb_build_object('key', 'business_settings', 'kind', 'configuration', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'hours_booking',
      'workspace_keys', '[]'::jsonb, 'tables', '["business_settings"]'::jsonb),
    jsonb_build_object('key', 'units', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["workspace_units"]'::jsonb),
    jsonb_build_object('key', 'class_rooms', 'kind', 'master_data', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'space',
      'workspace_keys', '[]'::jsonb, 'tables', '["session_rooms"]'::jsonb),
    jsonb_build_object('key', 'activities', 'kind', 'master_data', 'requires', '["class_rooms"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["service_categories"]'::jsonb),
    jsonb_build_object('key', 'passes', 'kind', 'master_data', 'requires', '["vat","activities","services"]'::jsonb,
      'merge_policy', 'keyed_update', 'group', 'pricing_credits',
      'workspace_keys', '[]'::jsonb, 'tables', '["session_entitlement_products"]'::jsonb),
    jsonb_build_object('key', 'features',$n$),
    ('export_workspace_configuration(uuid)', $p$'services',\s*?coalesce\(\(select jsonb_agg.*?'supply_class',\s*s\.supply_class\).*?'\[\]'::jsonb\),$p$,
      $n$'services', public.configuration_rows_export(p_workspace_id, 'services'),
      'workspace_units', public.configuration_rows_export(p_workspace_id, 'workspace_units'),
      'session_rooms', public.configuration_rows_export(p_workspace_id, 'session_rooms'),
      'service_categories', public.configuration_rows_export(p_workspace_id, 'service_categories'),
      'session_entitlement_products', public.configuration_rows_export(p_workspace_id, 'session_entitlement_products'),
      'business_settings', public.configuration_settings_export(p_workspace_id),$n$),
    -- the answers of the setup only for whoever may read them; otherwise the part is absent, which an import leaves alone
    ('export_workspace_configuration(uuid)', $p$'tables',\s*jsonb_build_object\($p$,
      $n$'tables', case when public.has_permission(p_workspace_id, 'manageConfiguration')
        then jsonb_build_object('workspace_setup_journeys', public.configuration_setup_export(p_workspace_id)) else '{}'::jsonb end || jsonb_build_object($n$),
    -- the record of a deployment has more readers than the answers of the setup, so it keeps none of them
    ('deploy_entities(uuid,uuid,text[])', $p$p_entities, v_snapshot, v_before,$p$,
      $n$p_entities, v_snapshot #- '{tables,workspace_setup_journeys}', v_before #- '{tables,workspace_setup_journeys}',$n$),
    ('export_workspace_configuration(uuid)', $p$'lexicon',\s*coalesce\(w\.lexicon$p$,
      $n$'business_kind', coalesce(public.setting_value(p_workspace_id, 'business.kind') #>> '{}', ''),
      'business_more_kinds', coalesce(public.setting_value(p_workspace_id, 'business.more_kinds') #>> '{}', ''),
      'lexicon', coalesce(w.lexicon$n$),
    ('import_workspace_configuration(uuid,jsonb,text)', $p$if v_t \? 'services' then$p$,
      $n$-- the rows that carry a key, the kinds and the settings are written by functions of their own
  v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.configuration_rows_import(p_workspace_id, v_ws, v_t, p_mode));
  if v_t ? 'services' and not public.configuration_rows_keyed(v_t->'services') then$n$),
    -- keyed rows are named one by one when they arrive, so the fence does not name their table
    ('configuration_source_fence(uuid,jsonb)', $p$v_present := v_present or coalesce\(v_t->v_key$p$,
      $n$v_present := v_present or not public.configuration_rows_keyed(v_t->v_key) and coalesce(v_t->v_key$n$),
    ('configuration_source_fence(uuid,jsonb)', $p$v_t := v_t - v_key;$p$, $n$v_t := public.configuration_rows_fence(v_t, v_key);$n$),
    ('configuration_change_set(uuid,jsonb,text[],text)', $p$if p_mode = 'merge' and not v_src_t \? v_k then continue; end if;$p$,
      $n$if p_mode = 'merge' and not v_src_t ? v_k then continue; end if;
        -- the import leaves alone what the source does not carry at all
        if not v_src_t ? v_k and (v_k in ('business_settings', 'workspace_setup_journeys') or exists (
             select 1 from jsonb_array_elements(public.configuration_row_spec()) s where s.value->>'table' = v_k)) then continue; end if;
        if v_k = 'workspace_setup_journeys' then
          v_items := v_items || public.configuration_setup_items(p_to, v_src_t->v_k);
          continue;
        end if;
        if public.configuration_rows_keyed(v_src_t->v_k) then
          v_items := v_items || public.configuration_rows_items(p_to, v_k, v_src_t->v_k, p_mode);
          continue;
        end if;$n$),
    ('configuration_change_set(uuid,jsonb,text[],text)', $p$if v_k = 'lexicon' then$p$,
      $n$-- what the business said it is stays: the import keeps it, so the preview says so
      if v_k like 'business\\_%' and (coalesce(v_src_ws->>'business_kind', '') = ''
           or p_mode = 'merge' and coalesce(v_dst->'workspace'->>'business_kind', '') <> '') then
        if v_k = 'business_kind' and coalesce(v_after #>> '{}', '') not in ('', v_dst->'workspace'->>'business_kind') then
          v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
            'before', v_dst->'workspace'->v_k, 'after', v_dst->'workspace'->v_k, 'attention', true, 'reason', 'kept_here');
        end if;
        continue;
      end if;
      if v_k = 'lexicon' then$n$),
    ('entity_row_key(text,jsonb)', $p$when 'workspace_roles' then$p$, $n$when 'business_settings' then p_row->>'key'
    when 'workspace_setup_journeys' then 'setup_answers'
    when 'workspace_roles' then$n$),
    ('template_publication_rules()', $p$'features', jsonb_build_object\('allowed', true\)$p$,
      $n$'business_kinds', jsonb_build_object('allowed', true),
    'business_settings', jsonb_build_object('allowed', true,
      'reason', 'choices and numbers only; no text, no amount and nothing of a till, the law or the installation'),
    'setup_answers', jsonb_build_object('allowed', true,
      'reason', 'yes, no and levels only; who answered and when stays'),
    'units', jsonb_build_object('allowed', true),
    'class_rooms', jsonb_build_object('allowed', true,
      'reason', 'the rooms and their rules; the place on the plan and who hires them stay'),
    'activities', jsonb_build_object('allowed', true,
      'reason', 'without the people who teach them'),
    'passes', jsonb_build_object('allowed', true,
      'reason', 'the catalogue only; what a member bought stays with that member'),
    'features', jsonb_build_object('allowed', true)$n$),
    ('save_workspace_as_template(uuid,text,text,text,text,text[],text[])', $p$if 'invitations' = any \(v_publishable\) then$p$,
      $n$perform public.configuration_text_check(p_workspace_id, v_config || jsonb_build_object('template',
    jsonb_build_object('name', p_name, 'description', coalesce(p_description, ''), 'tags', array_to_string(coalesce(p_tags, '{}'), ' '))));
  if 'invitations' = any (v_publishable) then$n$),
    ('template_local_needs(uuid)', $p$return coalesce\(\(select jsonb_agg\(s order by ord\)$p$,
      $n$return coalesce((select jsonb_agg(n.need) from (
           -- a class arrives without its teacher, and an amount never changes its currency: each is named, with what it is about
           select jsonb_build_object('slot', 'class_teacher', 'required', true, 'route', '/services', 'fields', jsonb_build_array('tables.services[]'),
                    'names', jsonb_agg(e->'name' order by e->>'name')) as need
             from jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->'services', '[]'::jsonb)) e
            where e->>'offered_as' is not null having count(*) > 0
           union all
           select jsonb_build_object('slot', 'prices', 'required', true, 'route', '/services', 'currency', e->>'currency',
                    'fields', jsonb_build_array('tables.services[].price_cents', 'tables.session_entitlement_products[].price_minor'),
                    'names', jsonb_agg(e->'name' order by e->>'name'))
             from jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->'services', '[]'::jsonb)
                    || coalesce(v_tpl.configuration->'tables'->'session_entitlement_products', '[]'::jsonb)) e
            where e->>'currency' is not null group by e->>'currency') n), '[]'::jsonb)
      || coalesce((select jsonb_agg(s order by ord)$n$)
    ) v(fn, pattern, new) loop
    v_def := pg_temp.place_replace(pg_get_functiondef(('public.' || v_p.fn)::regprocedure), v_p.pattern, v_p.new);
    if v_def is null then raise exception '1463: the place in % is not there exactly once', v_p.fn using errcode = 'DKG11'; end if;
    execute v_def;
  end loop;
end
$do$;

-- ── what the inspection of a saved configuration knows ───────────────────────────────────────────────────────────
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.business_settings[].key', '{"entity":"business_settings","type":"text","portability":"literal","absent":"inherit","key":"key","process":"operations"}'),
('tables.business_settings[].value', '{"entity":"business_settings","type":"text","portability":"literal","absent":"inherit","key":"key","process":"operations"}'),
('tables.service_categories[].built_in', '{"entity":"activities","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].code', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].label', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].rooms', '{"entity":"activities","type":"list","portability":"reference","absent":"inherit","key":"label","bindings":["session_rooms.row_key"],"process":"membershipCommerce"}'),
('tables.service_categories[].row_key', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_cancel_hours', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_closes_minutes', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_late_cost', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_max_places', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_min_participants', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_no_show_cost', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_opens_days', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_promote_until_minutes', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].session_waiting_list', '{"entity":"activities","type":"boolean","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].sort_order', '{"entity":"activities","type":"integer","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].variant', '{"entity":"activities","type":"text","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.service_categories[].words', '{"entity":"activities","type":"map","portability":"literal","absent":"inherit","key":"label","process":"membershipCommerce"}'),
('tables.services[].activity', '{"entity":"services","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["service_categories.row_key"],"process":"membershipCommerce"}'),
('tables.services[].currency', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].delivery', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].description', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].duration_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].level', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].min_age', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offer_eligibility', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offer_fees_cents', '{"entity":"services","type":"cents","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offer_party_size', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offer_resource', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offer_unit', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].offered_as', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].purchasable', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].room_kind', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].row_key', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].sellable', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_buffer_after_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_buffer_before_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_cancel_hours', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_closes_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_deposit_percent', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_join', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_late_cost', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_max_places', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_min_participants', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_no_show_cost', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_opens_days', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_promote_until_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_step_minutes', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].session_waiting_list', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].sort_order', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].stockable', '{"entity":"services","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].supply_class', '{"entity":"services","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.services[].usual_capacity', '{"entity":"services","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].active', '{"entity":"passes","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].activities', '{"entity":"passes","type":"list","portability":"reference","absent":"inherit","key":"name","bindings":["service_categories.row_key"],"process":"membershipCommerce"}'),
('tables.session_entitlement_products[].covers', '{"entity":"passes","type":"map","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].currency', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].fee_rule', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].kind', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].name', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].price_minor', '{"entity":"passes","type":"cents","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].quota', '{"entity":"passes","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].quota_basis', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].quota_period', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].row_key', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].service', '{"entity":"passes","type":"text","portability":"reference","absent":"inherit","key":"name","bindings":["services.row_key"],"process":"membershipCommerce"}'),
('tables.session_entitlement_products[].sessions', '{"entity":"passes","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].share_pct', '{"entity":"passes","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].unit', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].validity_days', '{"entity":"passes","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].validity_months', '{"entity":"passes","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_entitlement_products[].validity_rule', '{"entity":"passes","type":"text","portability":"literal","absent":"inherit","key":"name","process":"membershipCommerce"}'),
('tables.session_rooms[].capacity', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].kind', '{"entity":"class_rooms","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].name', '{"entity":"class_rooms","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_ahead_days', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_approval', '{"entity":"class_rooms","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_cancel_hours', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_from_minute', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_max_minutes', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_min_minutes', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_notice_minutes', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_own_work', '{"entity":"class_rooms","type":"boolean","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].reserve_until_minute', '{"entity":"class_rooms","type":"integer","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.session_rooms[].row_key', '{"entity":"class_rooms","type":"text","portability":"literal","absent":"inherit","key":"name","process":"spaceManagement"}'),
('tables.workspace_units[].code', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].dimension', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].factor_den', '{"entity":"units","type":"integer","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].factor_num', '{"entity":"units","type":"integer","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].label', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].row_key', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].sort_order', '{"entity":"units","type":"integer","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_units[].un_ece_code', '{"entity":"units","type":"text","portability":"literal","absent":"inherit","key":"code","process":"operations"}'),
('tables.workspace_setup_journeys[].answers', '{"entity":"setup_answers","type":"map","portability":"literal","absent":"inherit","key":"setup_answers","process":"operations"}'),
('tables.workspace_setup_journeys[].catalogue_version', '{"entity":"setup_answers","type":"integer","portability":"literal","absent":"inherit","key":"setup_answers","process":"operations"}'),
('tables.workspace_setup_journeys[].levels', '{"entity":"setup_answers","type":"map","portability":"literal","absent":"inherit","key":"setup_answers","process":"operations"}'),
('workspace.business_kind', '{"entity":"business_kinds","type":"text","portability":"literal","absent":"product_default","process":"operations"}'),
('workspace.business_more_kinds', '{"entity":"business_kinds","type":"text","portability":"literal","absent":"product_default","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1463);
