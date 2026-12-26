-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- Selling an item that is made of others takes its components out of stock, all or none, and a return brings back exactly
-- what the sale took.
--   * The composition that counts is the newest one valid on the day of the sale; a till that sold offline sends its day.
--   * An invoice, the till, a delivery and a confirmed charge ask the same function for the components of a line.
--   * A movement of a component names the composition it came from; a movement of a plain item names none.
--   * A return reads the movements of its sale, component by component, never the composition of today.
--   * A composed item is never stocked: every door of the stock refuses it. A plain item moves as before.

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- audience: all row readers: who may read a movement may read the composition it came from
alter table public.stock_movements add column composition_id uuid references public.item_compositions (id);
comment on column public.stock_movements.composition_id is
  'The composition a sold component came from: written by the sales commands only, null for an item sold as itself.';
create index stock_movements_composition_idx on public.stock_movements (composition_id) where composition_id is not null;

-- The composition readers get a day: the newest revision valid on it, or the newest of all without one.
drop function public.item_parts_of_one(uuid, uuid);
drop function public.item_composition_in_use(uuid, uuid);
CREATE OR REPLACE FUNCTION public.item_composition_in_use(p_item_id uuid, p_variant_id uuid, p_day date DEFAULT NULL::date)
 RETURNS SETOF item_compositions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.*
    from public.item_compositions c
   where c.item_id = p_item_id and (c.variant_id is null or c.variant_id = p_variant_id)
     and (p_day is null or c.valid_from <= p_day)
     and not exists (select 1 from public.item_compositions n
                      where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision
                        and (p_day is null or n.valid_from <= p_day))
     and exists (select 1 from public.item_composition_parts p where p.composition_id = c.id)
   order by c.variant_id nulls last
   limit 1
$function$;
revoke execute on function public.item_composition_in_use(uuid, uuid, date) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.item_parts_of_one(p_item_id uuid, p_variant_id uuid, p_day date DEFAULT NULL::date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the items of the level, each once, with the revision it is made by
  v_level jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_depth integer := 0;
begin
  v_level := jsonb_build_array(jsonb_build_object('i', p_item_id, 'v', p_variant_id, 'q', 1,
    'c', (select c.id from public.item_composition_in_use(p_item_id, p_variant_id, p_day) c)));
  loop
    v_goods := v_goods || coalesce((select jsonb_agg(e) from jsonb_array_elements(v_level) e where e ->> 'c' is null), '[]'::jsonb);
    exit when not exists (select 1 from jsonb_array_elements(v_level) e where e ->> 'c' is not null);
    v_depth := v_depth + 1;
    if v_depth > public.item_composition_levels_max() then
      raise exception 'item %: its composition has more than % levels', p_item_id, public.item_composition_levels_max() using errcode = 'XX000';
    end if;
    select jsonb_agg(jsonb_build_object('i', n.i, 'v', n.v, 'q', n.q, 'c', (select c.id from public.item_composition_in_use(n.i, n.v, p_day) c)))
      into v_level
      from (select p.component_item_id as i, p.component_variant_id as v,
                   sum(l.q * public.stock_to_inventory(p.component_item_id, p.unit, p.quantity) * (100 + p.waste_percent) / 100) as q
              from jsonb_to_recordset(v_level) as l(q numeric, c uuid)
              join public.item_composition_parts p on p.composition_id = l.c
             group by p.component_item_id, p.component_variant_id) n;
  end loop;
  return query select g.i, g.v, sum(g.q) from jsonb_to_recordset(v_goods) as g(i uuid, v uuid, q numeric) group by g.i, g.v;
end;
$function$;
revoke execute on function public.item_parts_of_one(uuid, uuid, date) from public, anon, authenticated;

-- What a quantity of an item takes of each component by the revision of a day; the item itself for a plain one.
CREATE OR REPLACE FUNCTION public.item_parts_on_day(p_item_id uuid, p_variant_id uuid, p_quantity numeric, p_day date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.item_id, o.variant_id, round(o.quantity * p_quantity, 6), c.id, c.revision
    from public.item_parts_of_one(p_item_id, p_variant_id, p_day) o
    left join public.item_composition_in_use(p_item_id, p_variant_id, p_day) c on true
   order by o.item_id, o.variant_id nulls first
$function$;
-- The same by the newest revision, for a reader that asks about today's list.
create or replace function public.item_parts_of(p_item_id uuid, p_variant_id uuid, p_quantity numeric)
returns table (item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
language sql stable security definer set search_path to 'public' as $function$
  select * from public.item_parts_on_day(p_item_id, p_variant_id, p_quantity, null)
$function$;
revoke execute on function public.item_parts_on_day(uuid, uuid, numeric, date) from public, anon, authenticated;
revoke execute on function public.item_parts_of(uuid, uuid, numeric) from public, anon, authenticated;

-- Whether an item as a whole is made of others: by its own composition, or because each of its variants has one.
create or replace function public.item_is_composed(p_item_id uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.item_composition_in_use(p_item_id, null))
      or (exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.active)
          and not exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.active
                             and not exists (select 1 from public.item_composition_in_use(p_item_id, x.id))))
$function$;
revoke execute on function public.item_is_composed(uuid) from public, anon, authenticated;

-- Every component of an item on a day, over all its levels, with the unit its composition names; none for a plain item.
create or replace function public.item_made_of(p_item_id uuid, p_variant_id uuid, p_day date)
returns table (item_id uuid, variant_id uuid, unit text) language sql stable security definer set search_path to 'public' as $function$
  with recursive made (composition_id, depth) as (
    select c.id, 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day) c
    union
    select n.id, m.depth + 1
      from made m
      join public.item_composition_parts p on p.composition_id = m.composition_id
     cross join lateral public.item_composition_in_use(p.component_item_id, p.component_variant_id, p_day) n
     where m.depth <= public.item_composition_levels_max()
  )
  select distinct p.component_item_id, p.component_variant_id, p.unit
    from made m join public.item_composition_parts p on p.composition_id = m.composition_id
$function$;
revoke execute on function public.item_made_of(uuid, uuid, date) from public, anon, authenticated;

-- The name a refusal gives a component: the item, and its variant when it has one.
create or replace function public.item_part_name(p_item_id uuid, p_variant_id uuid)
returns text language sql stable security definer set search_path to 'public' as $function$
  select s.name || coalesce(' ' || (select x.canonical from public.item_variants x where x.id = p_variant_id), '')
    from public.services s where s.id = p_item_id
$function$;
revoke execute on function public.item_part_name(uuid, uuid) from public, anon, authenticated;

-- Locks what a sale moves: the compositions of the business against a change first, then the sold items and all their
-- components in one statement in id order. Every sale takes this one order. [p_sold] holds item_id and variant_id.
create or replace function public.sold_items_lock(p_workspace_id uuid, p_sold jsonb, p_day date)
returns void language plpgsql security definer set search_path to 'public' as $function$
declare
  v_ids uuid[];
begin
  perform pg_advisory_xact_lock_shared(hashtextextended('item_compositions|' || p_workspace_id::text, 0));
  -- a second statement: it sees a composition whose save the lock waited for
  select array_agg(distinct i.id) into v_ids
    from (select nullif(s ->> 'item_id', '')::uuid as item, nullif(s ->> 'variant_id', '')::uuid as variant
            from jsonb_array_elements(coalesce(p_sold, '[]'::jsonb)) s) s
   cross join lateral (select s.item as id union select m.item_id from public.item_made_of(s.item, s.variant, p_day) m) i;
  perform 1 from public.services where id = any (v_ids) and workspace_id = p_workspace_id order by id for update;
end;
$function$;
revoke execute on function public.sold_items_lock(uuid, jsonb, date) from public, anon, authenticated;

-- What a sold quantity takes of each component, in its inventory unit; no row for a plain item. A part too small for six
-- decimals is left out. A unit that lost its factor refuses the sale and names the component in the hint.
create or replace function public.sold_components(p_item_id uuid, p_variant_id uuid, p_unit text, p_quantity numeric, p_day date)
returns table (item_id uuid, variant_id uuid, quantity numeric, composition_id uuid)
language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_quantity numeric;
  v_name text;
begin
  if not exists (select 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day)) then
    return;
  end if;
  v_quantity := public.stock_to_inventory(p_item_id, p_unit, p_quantity);
  return query select p.item_id, p.variant_id, p.quantity, p.composition_id
                 from public.item_parts_on_day(p_item_id, p_variant_id, v_quantity, p_day) p where p.quantity > 0;
exception when sqlstate 'DKG02' then
  select min(public.item_part_name(m.item_id, m.variant_id)) into v_name
    from public.item_made_of(p_item_id, p_variant_id, p_day) m
    join public.services s on s.id = m.item_id
   where m.unit is distinct from s.inventory_unit
     and not exists (select 1 from public.unit_factor(s.workspace_id, s.id, m.unit, s.inventory_unit));
  raise exception '%', sqlerrm using errcode = 'DKG02', hint = coalesce(v_name, '');
end;
$function$;
revoke execute on function public.sold_components(uuid, uuid, text, numeric, date) from public, anon, authenticated;

-- The stock lines of one composed line, from the place it is sold from: per component the lots the first to expire first,
-- an expired one never. Null for a plain item. [p_taken] and [p_below] are the till's, as counter_goods_parts reads them.
create or replace function public.sold_line_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_unit text,
                                                  p_quantity numeric, p_day date, p_taken jsonb default null, p_below boolean default false)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  c record;
  v_parts jsonb := '[]'::jsonb;
  v_detail text;
begin
  if not exists (select 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day)) then
    return null;
  end if;
  for c in select * from public.sold_components(p_item_id, p_variant_id, p_unit, p_quantity, p_day) loop
    begin
      v_parts := v_parts || (
        select coalesce(jsonb_agg(x.value || jsonb_strip_nulls(jsonb_build_object('item_id', c.item_id, 'variant_id', c.variant_id,
                                                                                  'composition_id', c.composition_id)) order by x.ordinality), '[]'::jsonb)
          from jsonb_array_elements(public.counter_goods_parts(p_workspace_id, c.item_id, c.variant_id, p_from, trim_scale(c.quantity)::text,
                 (select s.inventory_unit from public.services s where s.id = c.item_id), '{}'::jsonb, coalesce(p_taken, '{}'::jsonb), p_below))
               with ordinality x);
    exception when sqlstate 'DKG03' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- away from the till a shortage is told with its place, as the invoice and the delivery tell it
      if p_taken is null then
        v_detail := public.stock_short_facts(c.item_id, p_from, (v_detail::jsonb ->> 'held')::numeric, c.quantity)::text;
      end if;
      raise exception '%', sqlerrm using errcode = 'DKG03', detail = v_detail, hint = public.item_part_name(c.item_id, c.variant_id);
    end;
  end loop;
  return v_parts;
end;
$function$;
revoke execute on function public.sold_line_parts(uuid, uuid, uuid, uuid, text, numeric, date, jsonb, boolean) from public, anon, authenticated;

-- The day whose composition a receipt sells by: the business's day of the sale for a sale replayed from a till that was
-- offline, else today.
create or replace function public.counter_sale_day(p_workspace_id uuid)
returns date language sql stable security definer set search_path to 'public' as $function$
  select coalesce(case when current_setting('deskilo.counter_offline_sync', true) = 'on'
                       then nullif(current_setting('deskilo.counter_offline_day', true), '')::date end,
                  public.workspace_today(p_workspace_id))
$function$;
revoke execute on function public.counter_sale_day(uuid) from public, anon, authenticated;

-- One line of the till as its stock lines: the components of a composed item, or the item itself.
create or replace function public.counter_line_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_quantity text,
                                                     p_unit text, p_input jsonb, p_taken jsonb, p_below boolean)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_parts jsonb;
begin
  if coalesce(p_quantity, '') ~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
    v_parts := public.sold_line_parts(p_workspace_id, p_item_id, p_variant_id, p_from, p_unit, p_quantity::numeric,
                                      public.counter_sale_day(p_workspace_id), p_taken, p_below);
  end if;
  return coalesce(v_parts, public.counter_goods_parts(p_workspace_id, p_item_id, p_variant_id, p_from, p_quantity, p_unit, p_input, p_taken, p_below));
end;
$function$;
revoke execute on function public.counter_line_parts(uuid, uuid, uuid, uuid, text, text, jsonb, jsonb, boolean) from public, anon, authenticated;

-- What a confirmed charge takes, from the selling place and the places inside it: the components of a composed item, or
-- the item itself.
drop function public.stock_take_in_tree(uuid, uuid, uuid, numeric);
-- restates 0847: 3 of 60 lines change
CREATE OR REPLACE FUNCTION public.stock_take_in_tree(p_workspace_id uuid, p_item_id uuid, p_root uuid, p_quantity numeric, p_variant_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(location_id uuid, lot_id uuid, quantity numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left numeric := p_quantity;
  r record;
  b record;
  v_take numeric;
  v_tracked boolean;
  v_today date := (now() at time zone coalesce(
    (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date;
  v_expired numeric;
begin
  for r in select * from public.stock_place_tree(p_workspace_id, p_root) loop
    exit when v_left <= 0;
    for b in
      select bal.lot_id as lot, bal.quantity as q
        from public.stock_balances bal left join public.stock_lots l on l.id = bal.lot_id
       where bal.workspace_id = p_workspace_id and bal.item_id = p_item_id and bal.location_id = r.id
         and bal.quantity > 0 and bal.variant_id is not distinct from p_variant_id
         and (l.id is null or l.expires_on is null or l.expires_on >= v_today)
       order by (bal.lot_id is not null), l.expires_on nulls last, l.created_datetime
    loop
      exit when v_left <= 0;
      v_take := least(b.q, v_left);
      location_id := r.id;
      lot_id := b.lot;
      quantity := v_take;
      return next;
      v_left := v_left - v_take;
    end loop;
  end loop;
  if v_left > 0 then
    select coalesce(sum(bal.quantity), 0) into v_expired
      from public.stock_balances bal join public.stock_lots l on l.id = bal.lot_id
     where bal.workspace_id = p_workspace_id and bal.item_id = p_item_id and bal.quantity > 0
       and bal.variant_id is not distinct from p_variant_id and l.expires_on < v_today
       and bal.location_id in (select t.id from public.stock_place_tree(p_workspace_id, p_root) t);
    if v_expired > 0 and v_expired >= v_left then
      raise exception 'what is left in the main store is past its date: % of % are there fit to sell', p_quantity - v_left, p_quantity
        using errcode = 'DKG15', detail = jsonb_build_object('scope', 'main_store', 'item_id', p_item_id,
                'held', (p_quantity - v_left)::text, 'asked', p_quantity::text)::text;
    end if;
    select (s.tracking <> 'none') into v_tracked from public.services s where s.id = p_item_id;
    if coalesce(v_tracked, false)
       or not coalesce((public.setting_value(p_workspace_id, 'stock.allow_negative') #>> '{}')::boolean, false) then
      raise exception 'not enough in the main store: % of % are there', p_quantity - v_left, p_quantity
        using errcode = 'DKG03', detail = jsonb_build_object('scope', 'main_store', 'item_id', p_item_id,
                'held', (p_quantity - v_left)::text, 'asked', p_quantity::text)::text;
    end if;
    location_id := p_root;
    lot_id := null;
    quantity := v_left;
    return next;
  end if;
end;
$function$;
revoke execute on function public.stock_take_in_tree(uuid, uuid, uuid, numeric, uuid) from public, anon, authenticated;

create or replace function public.charge_goods_lines(p_workspace_id uuid, p_item_id uuid, p_root uuid, p_quantity numeric)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  c record;
  v_day date := public.workspace_today(p_workspace_id);
  v_composed boolean := exists (select 1 from public.item_composition_in_use(p_item_id, null, v_day));
  v_to uuid := public.stock_place(p_workspace_id, 'customer');
  v_lines jsonb := '[]'::jsonb;
  v_state text;
  v_detail text;
begin
  for c in select p.item_id, p.variant_id, p.quantity, p.composition_id from public.sold_components(p_item_id, null, null, p_quantity, v_day) p
           union all select p_item_id, null, p_quantity, null where not v_composed loop
    begin
      v_lines := v_lines || coalesce((
        select jsonb_agg(jsonb_build_object('item_id', c.item_id, 'lot_id', x.lot_id, 'from', x.location_id,
                                            'to', v_to, 'quantity', x.quantity::text, 'expired_ack', true)
                         || jsonb_strip_nulls(jsonb_build_object('variant_id', c.variant_id, 'composition_id', c.composition_id)))
          from public.stock_take_in_tree(p_workspace_id, c.item_id, p_root, c.quantity, c.variant_id) x), '[]'::jsonb);
    exception when sqlstate 'DKG03' or sqlstate 'DKG15' then
      if not v_composed then raise; end if;
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
      raise exception '%', sqlerrm using errcode = v_state, detail = v_detail, hint = public.item_part_name(c.item_id, c.variant_id);
    end;
  end loop;
  return v_lines;
end;
$function$;
revoke execute on function public.charge_goods_lines(uuid, uuid, uuid, numeric) from public, anon, authenticated;

-- A confirmed charge takes the components of what was sold.
do $patch$
declare
  v_def text := pg_get_functiondef('public.apply_stock_on_confirm()'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$perform 1 from public\.services s where s\.id = v_service_id for update;.*?v_qty\) x\), '\[\]'::jsonb\),$p$,
    $n$perform public.sold_items_lock(new.workspace_id, jsonb_build_array(jsonb_build_object('item_id', v_service_id)), public.workspace_today(new.workspace_id));
      perform 1 from public.services s where s.id = v_service_id for update;
      perform public.stock_apply_lines(new.workspace_id, new.actor_member_id, new.id,
        public.charge_goods_lines(new.workspace_id, v_service_id, v_main, v_qty),$n$);
  if v_def is null then
    raise exception 'apply_stock_on_confirm: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- The one writer of the stock keeps the composition, refuses a composed item and names the component that is short.
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_apply_lines(uuid, uuid, uuid, jsonb, text, timestamptz, jsonb, text)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(\n    -- a counter link is the counter commands' own)$p$,
    $n$
    -- a composition is named by the sales commands only: each switches its own link on, a charge comes over the bridge
    if nullif(e ->> 'composition_id', '') is not null then
      v_links := v_links || jsonb_build_object('composition_id', e ->> 'composition_id');
    end if;
    if v_links ? 'composition_id'
       and not (p_reason = 'sale'
                and ('on' in (coalesce(current_setting('deskilo.invoice_links', true), ''), coalesce(current_setting('deskilo.counter_links', true), ''),
                              coalesce(current_setting('deskilo.delivery_links', true), ''))
                     or (p_mode = 'bridge' and p_links ? 'event_id'))) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    -- an item made of others is never stocked, by whichever door; a return brings back what was sold as itself, and a sale
    -- made offline before the item was composed sold the item itself: the day of that sale is asked, else today
    if p_mode <> 'return' and exists (select 1 from public.item_composition_in_use(v_item.id,
         case when e ->> 'variant_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then (e ->> 'variant_id')::uuid end,
         public.counter_sale_day(p_workspace_id))) then
      perform public.stock_config_refuse('item_id', 'composition_not_stocked');
    end if;\1$n$);
  v_def := pg_temp.place_replace(v_def, $p$(end;\s*end if;\s*)raise;(\s*end;\s*declare\s*v_sqlstate text;)$p$,
    $n$\1-- a component that is short is named beside the facts
      if v_links ? 'composition_id' then
        declare
          v_facts text;
        begin
          get stacked diagnostics v_facts = pg_exception_detail;
          raise exception '%', sqlerrm using errcode = 'DKG03', detail = v_facts, hint = public.item_part_name(v_item.id, v_var);
        end;
      end if;
      raise;\2$n$);
  v_def := pg_temp.place_replace(v_def, $p$(\n\s*)(raise exception '%', v_msg using errcode = v_sqlstate,)$p$,
    $n$\1-- a component whose pieces nobody named, or that are not there, is named itself
      if v_links ? 'composition_id' then
        raise exception '%', v_msg using errcode = v_sqlstate, hint = public.item_part_name(v_item.id, v_var),
          detail = (coalesce(nullif(v_detail, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
      end if;\1\2$n$);
  if v_def is null then
    raise exception 'stock_apply_lines: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- The movement keeps the composition it came from.
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_record(uuid, uuid, uuid, uuid, uuid, numeric, text, numeric, timestamptz, text, uuid, uuid, integer, integer, jsonb, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$counter_line_id, invoice_line_id,$p$,
    $n$counter_line_id, invoice_line_id, composition_id,$n$);
  v_def := pg_temp.place_replace(v_def, $p$(nullif\(p_links ->> 'invoice_line_id', ''\)::uuid,)$p$,
    $n$\1 nullif(p_links ->> 'composition_id', '')::uuid,$n$);
  if v_def is null then
    raise exception 'stock_record: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- What a sale already takes of an item without lots is kept per item: two of them at one place are not one.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_goods_parts(uuid, uuid, uuid, uuid, text, text, jsonb, jsonb, boolean)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$coalesce\(v_lot::text, '-'\)$p$,
    $n$coalesce(v_lot::text, '-' || p_item_id::text || coalesce(p_variant_id::text, ''))$n$);
  if v_def is null then
    raise exception 'counter_goods_parts: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- The till sells the components of a composed line.
-- restates 1084: 12 of 291 lines change
CREATE OR REPLACE FUNCTION public.counter_receipt_finalize_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_op public.counter_country_operations;
  v_regime text;
  v_tp date;
  v_input jsonb := '[]'::jsonb;
  l public.counter_receipt_lines;
  v_calc jsonb;
  v_total bigint;
  v_tax bigint;
  v_net bigint;
  v_number text;
  v_frozen jsonb;
  v_breakdown jsonb;
  v_t jsonb;
  v_sum bigint := 0;
  v_part int := 0;
  v_amount bigint;
  v_kind text;
  v_other public.counter_receipts;
  v_result jsonb;
  r jsonb;
  v_no int := 0;
  v_named uuid[];
  v_tender public.counter_tenders;
  v_goods jsonb;
  v_back jsonb := '[]'::jsonb;
  v_main uuid;
  v_sess public.counter_till_sessions;
  v_gno int;
  v_line_id uuid;
  p jsonb;
  v_tracks jsonb := '[]'::jsonb;
  v_items uuid[];
  v_taken jsonb := '{}'::jsonb;
  v_key text;
  v_till uuid;
  v_below boolean;
  v_place uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or coalesce(jsonb_typeof(p_tenders), '') <> 'array' then
    -- #4436: refused with the counter's code for a receipt that misses its essentials (was a bare 22023)
    perform public.refuse('DKL02', null, 'a receipt is finalized with a request id, its revision and its tenders');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_expected_revision::text, '') || '|' || p_tenders::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_finalize', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the session of the sale, share-locked: a close (for update) waits for this transaction, and a session closed first refuses it
  if public.feature_effective(p_workspace_id, 'counterTillSessions') then
    select * into v_sess from public.counter_till_sessions s where s.id = v_rec.till_session_id for share;
    if v_sess.id is null or v_sess.state <> 'open' then
      raise exception 'open the till first' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', case when v_sess.id is null then 'till_open_first' else 'closed' end, 'till_id', v_sess.till_id)::text;
    end if;
  end if;
  -- the country operation first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'issue_receipt');
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'issue_receipt');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
  if jsonb_array_length(p_tenders) > 0 then
    perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  end if;
  if v_rec.financial_subject_id is null and coalesce(public.setting_value(p_workspace_id, 'counter.customerless_sales') #>> '{}', 'allowed') = 'refused' then
    raise exception 'this business names a customer on every sale' using errcode = 'DKL05';
  end if;
  if v_rec.source_ref <> '' then
    select * into v_other from public.counter_receipts o
     where o.workspace_id = p_workspace_id and o.source_kind = v_rec.source_kind and o.source_ref = v_rec.source_ref
       and o.state = 'finalized' and o.kind = 'sale';
    if v_other.id is not null then
      raise exception 'a receipt was already issued for this source' using errcode = 'DKL04',
        detail = jsonb_build_object('receipt_id', v_other.id, 'number', v_other.number)::text;
    end if;
  end if;
  v_tp := public.workspace_today(p_workspace_id);
  for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id order by x.line_no loop
    v_input := v_input || jsonb_build_array(l.frozen -> 'input');
  end loop;
  v_calc := public.counter_lines_of(p_workspace_id, v_input, v_rec.currency, v_rec.price_basis, v_tp);
  if jsonb_array_length(v_calc -> 'missing') > 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
      detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_calc -> 'missing') x);
  end if;
  v_total := (v_calc #>> '{totals,gross_minor}')::bigint;
  v_tax := (v_calc #>> '{totals,tax_minor}')::bigint;
  v_net := (v_calc #>> '{totals,net_minor}')::bigint;
  if v_total <= 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'total_not_positive';
  end if;
  -- #4478: a returned deposit taxed where the sale is not can make the tax negative; never beyond the total either way
  if abs(v_tax) > v_total then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'tax_beyond_total';
  end if;
  -- the tenders: the cash and other ones named here, each of its own part, and the card ones already accepted on this
  -- receipt (named by id), adding to the total exactly; an authorization still open (requested or unknown) is never
  -- passed over, a refused one is not paid
  if exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id
                and (t.state in ('requested', 'unknown') or (t.state = 'accepted' and t.reconciliation = 'needed'))) then
    raise exception 'a card authorization of this sale is still open' using errcode = 'DKL06', detail = 'tender_open';
  end if;
  if jsonb_array_length(p_tenders) = 0 and not exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted') then
    raise exception 'a sale is settled by its tenders' using errcode = 'DKL06', detail = 'tenders_missing';
  end if;
  v_named := array[]::uuid[];
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then
      select * into v_tender from public.counter_tenders t
       where t.id = nullif(v_t ->> 'tender_id', '')::uuid and t.receipt_id = v_rec.id and t.workspace_id = p_workspace_id;
      if v_tender.id is null or v_tender.kind <> 'card' or v_tender.state <> 'accepted' or v_tender.reconciliation = 'needed' or v_tender.id = any (v_named) then
        raise exception 'this tender is not an accepted card tender of this sale' using errcode = 'DKL06', detail = 'tender_state';
      end if;
      v_named := v_named || v_tender.id;
      v_sum := v_sum + v_tender.amount_minor;
      continue;
    end if;
    v_kind := v_t ->> 'kind';
    if v_kind is null or v_kind not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    if coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    -- #4971: the cash handed over, with a cash tender only, never short of it
    if v_t ? 'cash_given_minor' and (v_kind <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  -- an accepted card tender of this receipt that the caller did not name is still money taken: it counts
  v_sum := v_sum + coalesce((select sum(t.amount_minor) from public.counter_tenders t
                              where t.receipt_id = v_rec.id and t.state = 'accepted' and not (t.id = any (v_named))), 0);
  if v_sum <> v_total then
    raise exception 'the tenders do not add up to the total' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
  -- everything is accepted: now the number
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  select coalesce(jsonb_agg(jsonb_build_object('percent', g.pct, 'category', g.cat, 'gross_minor', g.gross::text,
                                               'net_minor', g.net::text, 'tax_minor', (g.gross - g.net)::text) order by g.pct desc, g.cat), '[]'::jsonb)
    into v_breakdown
    from (select (x #>> '{line,vat_percent}')::numeric pct, x #>> '{line,vat_category}' cat,
                 sum((x #>> '{line,commercial,amounts,gross_minor}')::bigint) gross,
                 sum((x #>> '{line,commercial,amounts,net_minor}')::bigint) net
            from jsonb_array_elements(v_calc -> 'lines') x group by 1, 2) g;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_frozen := jsonb_build_object(
    'version', 1, 'number', v_number, 'currency', v_rec.currency, 'price_basis', v_rec.price_basis,
    'issued_at', now(), 'tax_point', v_tp,
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_calc -> 'lines') x),
    'totals', v_calc -> 'totals', 'tax_breakdown', v_breakdown,
    'source', jsonb_build_object('kind', v_rec.source_kind, 'ref', v_rec.source_ref),
    'financial_subject_id', v_rec.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_no := v_no + 1;
    update public.counter_receipt_lines set frozen = (r -> 'line') || jsonb_build_object('input', r -> 'input'),
           net_minor = (r #>> '{line,commercial,amounts,net_minor}')::bigint, tax_minor = (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
           gross_minor = (r #>> '{line,commercial,amounts,gross_minor}')::bigint, quantity = (r #>> '{line,commercial,quantity}')::numeric
     where receipt_id = v_rec.id and line_no = v_no;
  end loop;
  select coalesce(max(t.part), 0) into v_part from public.counter_tenders t where t.receipt_id = v_rec.id;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then continue; end if;
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id,
                                        cash_given_minor, change_minor)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  -- goods: the movements of each goods line through the one stock path, in this transaction and under this request id,
  -- linked to this receipt and to the line: a line that cannot leave (not enough, expired, a variant, a lot or the pieces
  -- to name) rolls the whole sale back, number included; issuing the receipt moves nothing else, and a replay answers
  -- without moving anything again. #4436: a lot-tracked line without a lot leaves from the lots on hand, one movement per lot.
  v_goods := '[]'::jsonb;
  v_gno := 0;
  -- the place this sale takes from is its till's: the session of the receipt names the till; a receipt without a
  -- session sells from the business's selling place
  select s.till_id into v_till from public.counter_till_sessions s where s.id = v_rec.till_session_id;
  -- the goods items are locked BEFORE their lots are planned, in id order as the stock path locks them (0847): a sale on
  -- another till waits here, then plans from what the first one left, and two tills never draw the same lot twice
  v_items := array(select distinct (x ->> 'item_id')::uuid from jsonb_array_elements(v_calc -> 'lines') x
                    where x #>> '{line,supply}' = 'goods'
                      and coalesce(x ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x ->> 'item_id', 'variant_id', x #>> '{input,variant_id}'))
      from jsonb_array_elements(v_calc -> 'lines') x where x #>> '{line,supply}' = 'goods' and (x ->> 'item_id') = any (v_items::text[])),
    public.counter_sale_day(p_workspace_id));
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_gno := v_gno + 1;
    -- a returned deposit comes back into stock, from the customer to the selling place itself
    if r #>> '{line,supply}' = 'goods' and r #>> '{line,kind}' = 'deposit_return' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, v_till));
      if v_main is null then
        raise exception 'no place to take the goods back to' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.line_no = v_gno;
      v_back := v_back || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', r ->> 'item_id', 'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}',
        'from', public.stock_place(p_workspace_id, 'customer'), 'to', v_main, 'counter_line_id', v_line_id)));
    elsif r #>> '{line,supply}' = 'goods' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, v_till));
      if v_main is null then
        raise exception 'no place to take the goods from' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.line_no = v_gno;
      -- a line that names its place leaves from that place alone; any other from the selling place and every place
      -- below it. What the earlier lines of this sale already take at each place is planned around, not drawn twice
      v_below := nullif(r #>> '{input,from_location_id}', '') is null;
      for p in select value from jsonb_array_elements(public.counter_line_parts(p_workspace_id, (r ->> 'item_id')::uuid,
                 nullif(r #>> '{input,variant_id}', '')::uuid, v_main, r #>> '{line,commercial,quantity}',
                 r #>> '{line,commercial,unit,code}', r -> 'input', v_taken, v_below)) loop
        v_place := coalesce(nullif(p ->> 'from', '')::uuid, v_main);
        if p ? 'taken' then
          v_key := v_place::text || ':' || coalesce(p ->> 'lot_id',
            '-' || coalesce(p ->> 'item_id', r ->> 'item_id')
                || coalesce(case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end, ''));
          v_taken := v_taken || jsonb_build_object(v_key, (coalesce((v_taken ->> v_key)::numeric, 0) + (p ->> 'taken')::numeric)::text);
        end if;
        v_goods := v_goods || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          -- a component of a composed line names itself
          'item_id', coalesce(p ->> 'item_id', r ->> 'item_id'),
          'variant_id', case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end,
          'quantity', p ->> 'quantity', 'unit', p ->> 'unit',
          'from', v_place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', p ->> 'lot_id',
          'units', p -> 'units', 'composition_id', p ->> 'composition_id', 'counter_line_id', v_line_id)));
      end loop;
    end if;
  end loop;
  -- #4478: under a request id of their own, derived from the sale's: a movement is keyed by its request and line
  if jsonb_array_length(v_back) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, v_me, md5(p_request_id::text || ':deposit_return')::uuid, v_back, 'return_in', now(),
                                     jsonb_build_object('counter_receipt_id', v_rec.id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
  if jsonb_array_length(v_goods) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_goods, 'sale', now(),
                                     jsonb_build_object('counter_receipt_id', v_rec.id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
    -- #4436: what each goods line took, frozen with it while the receipt is still a draft
    for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.frozen ->> 'supply' = 'goods'
                       and x.frozen ->> 'kind' is distinct from 'deposit_return' order by x.line_no loop
      update public.counter_receipt_lines x
         set frozen = x.frozen || jsonb_build_object('tracks', public.stock_tracks_of(p_workspace_id,
               array(select m.id from public.stock_movements m
                      where m.workspace_id = p_workspace_id and m.counter_line_id = l.id and m.reason = 'sale')))
       where x.id = l.id
       returning * into l;
      v_tracks := v_tracks || jsonb_build_array(jsonb_build_object('line_no', l.line_no, 'line_id', l.id, 'tracks', l.frozen -> 'tracks'));
    end loop;
    v_frozen := jsonb_set(v_frozen, '{lines}',
      (select jsonb_agg(x.frozen - 'input' order by x.line_no) from public.counter_receipt_lines x where x.receipt_id = v_rec.id));
  end if;
  update public.counter_receipts set state = 'finalized', number = v_number, frozen = v_frozen, total_minor = v_total, tax_minor = v_tax,
         operation_id = v_op.id, fiscal_assumption = v_regime, finalized_by_member_id = v_me, finalized_at = now()
   where id = v_rec.id;
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'number', v_number, 'currency', v_rec.currency,
    'totals', v_calc -> 'totals', 'tenders', (select count(*) from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted'),
    'lines', v_tracks, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_finalize', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_receipt_finalize_v1(uuid, uuid, uuid, integer, jsonb) from public, anon;


-- A sale replayed from a till sells by the day it was made.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_offline_sync_v1(uuid, uuid, timestamptz, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(perform set_config\('deskilo\.counter_offline_sync', 'on', true\);)$p$,
    $n$\1
        -- the composition of a sale is the one of its day, in the time of the business
        perform set_config('deskilo.counter_offline_day', (v_at at time zone coalesce(
          (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date::text, true);$n$);
  if v_def is null then
    raise exception 'counter_offline_sync_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- restates 1068: 17 of 151 lines change
CREATE OR REPLACE FUNCTION public.standalone_invoice_goods_post(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_code text;
  v_from uuid;
  v_to uuid;
  l jsonb;
  v_idx integer := 0;
  v_count integer := 0;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_qty numeric;
  v_inv_qty numeric;
  v_unit text;
  v_line_id text;
  v_units jsonb;
  v_base jsonb;
  v_parts jsonb;
  t record;
  v_state text;
  v_detail text;
  v_fact text;
  v_hint text;
begin
  select * into v_inv from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_inv.id is null
     or not exists (select 1 from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_off';
  end if;
  -- #4561: with goods delivered on a delivery of their own, the issue takes nothing out
  if public.feature_effective(p_workspace_id, 'goodsDelivery') then
    return 0;
  end if;
  -- the place the business sells from: a place that holds stock and is in use
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- every item of the invoice and what it is made of locked first, in id order: opposing requests cannot deadlock
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods'), public.workspace_today(p_workspace_id));
  perform set_config('deskilo.invoice_links', 'on', true);
  for l in select e from jsonb_array_elements(v_inv.lines) e loop
    v_idx := v_idx + 1;
    continue when coalesce(l ->> 'supply', '') <> 'goods';
    select * into v_item from public.services
     where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_qty := (l #>> '{commercial,quantity}')::numeric;
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    v_line_id := l #>> '{commercial,line_id}';
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from,
                                                   'to', v_to, 'invoice_line_id', v_line_id));
    begin
      v_parts := '[]'::jsonb;
      if exists (select 1 from public.item_composition_in_use(v_item.id, v_var, public.workspace_today(p_workspace_id))) then
        -- made of others: its components leave, all or none
        select coalesce(jsonb_agg(v_base - 'variant_id' || c.value order by c.ordinality), '[]'::jsonb) into v_parts
          from jsonb_array_elements(public.sold_line_parts(p_workspace_id, v_item.id, v_var, v_from, v_unit, v_qty,
                 public.workspace_today(p_workspace_id))) with ordinality c;
      elsif v_item.tracking = 'none' or v_lot is not null then
        v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
          'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
      else
        v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
        if jsonb_typeof(v_units) = 'array' then
          -- the pieces named: each part is the lot its pieces carry
          if jsonb_array_length(v_units) <> v_inv_qty then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
          select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                    'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
                 bool_or(g.lot_id is null)
            into v_parts, v_fact
            from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                    from jsonb_array_elements(v_units) with ordinality u (value, o)
                    left join lateral (
                      select tu.lot_id from public.stock_tagged_units tu
                       where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                         and tu.id = coalesce(
                               case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                               (select tg.piece_id from public.stock_tags tg
                                 where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                   and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                   group by p.lot_id) g;
          if v_fact::boolean then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
        else
          -- the stock path's own choice: the earliest expiry first, a part per lot
          for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
            if t.lot_id is null then
              raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_not_enough';
            end if;
            v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
              'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
          end loop;
        end if;
      end if;
      perform public.stock_apply_lines(p_workspace_id, p_actor,
        md5('invoice_sale:' || p_invoice_id::text || ':' || v_line_id)::uuid, v_parts, 'sale', now(),
        jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    -- the refusals the stock path names; anything else is a fault and stops the issue
    exception when sqlstate 'DKI01' or sqlstate 'DKG02' or sqlstate 'DKG03' or sqlstate 'DKG04' or sqlstate 'DKG05' or sqlstate 'DKG06'
              or sqlstate 'DKG07' or sqlstate 'DKG11' or sqlstate 'DKG12' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25'
              or sqlstate 'DKG26' then
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail,
        v_hint = pg_exception_hint;
      if v_state = 'DKI01' then
        raise;
      end if;
      v_fact := case
        when v_state = 'DKG03' then 'stock_not_enough'
        when v_state in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'stock_pieces'
        when v_state = 'DKG06' then 'stock_lot'
        when v_state = 'DKG12' then 'variant'
        when v_state = 'DKG02' then 'unit'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%lot_expired%' then 'stock_lot_expired'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%units%' then 'stock_pieces'
        when v_state in ('DKG04', 'DKG05', 'DKG07', 'DKG11') then 'stock'
        end;
      if v_fact is null then
        raise;
      end if;
      if v_hint <> '' then
        -- the component that stopped the line, by its name
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact, hint = v_hint;
      end if;
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact;
    end;
    v_count := v_count + 1;
  end loop;
  perform set_config('deskilo.invoice_links', 'off', true);
  -- #4436: what the lines took is frozen with the invoice
  perform public.invoice_goods_tracks_freeze(p_workspace_id, p_invoice_id);
  return v_count;
end
$function$;
revoke execute on function public.standalone_invoice_goods_post(uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1275: 55 of 306 lines change
CREATE OR REPLACE FUNCTION public.deliver_goods_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb, p_request_id uuid, p_day date DEFAULT NULL::date, p_place_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_done public.goods_deliveries;
  v_src jsonb;
  v_invoice uuid;
  v_from uuid;
  v_to uuid;
  v_code text;
  r jsonb;
  l jsonb;
  v_line_id uuid;
  v_qty numeric;
  v_left numeric;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_units jsonb;
  v_unit text;
  v_inv_qty numeric;
  v_base jsonb;
  v_parts jsonb;
  v_moved jsonb;
  v_fact text;
  v_short jsonb;
  v_detail text;
  v_taken numeric;
  t record;
  v_delivery uuid := gen_random_uuid();
  v_dl uuid;
  v_out jsonb := '[]'::jsonb;
  v_went jsonb;
  v_day date;
  v_digest text;
  v_picked jsonb;
  v_named boolean;
  v_lots uuid[];
  v_unit_codes jsonb;
  v_today date := public.workspace_today(p_workspace_id);
  v_composed boolean;
  v_other record;
  v_hint text;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  -- the pieces, the day and the place are part of what a request is recognised by
  v_digest := encode(sha256(convert_to(jsonb_build_object('kind', p_source_kind, 'source', p_source_id, 'day', p_day,
    'place', p_place_id, 'lines', case when jsonb_typeof(p_lines) = 'array' then
      (select jsonb_agg(e order by e ->> 'line_id') from jsonb_array_elements(p_lines) e) end)::text, 'UTF8')), 'hex');
  select * into v_done from public.goods_deliveries where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    -- a delivery from before the digest was kept is answered as it always was
    if v_done.request_digest <> v_digest then
      perform public.refuse('DKG30', null, 'this request id already holds another request');
    end if;
    return jsonb_build_object('delivery_id', v_done.id, 'replayed', true);
  end if;
  -- the source, locked: two deliveries of one source take turns
  if p_source_kind = 'invoice' then
    perform 1 from public.invoices i where i.id = p_source_id and i.workspace_id = p_workspace_id for update;
    v_invoice := p_source_id;
    perform 1 from public.customer_orders o
     where o.workspace_id = p_workspace_id
       and o.id in (select i.order_id from public.customer_order_invoicings i
                     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id)
       for update;
  elsif p_source_kind = 'quote' then
    perform 1 from public.customer_quotes q where q.id = p_source_id and q.workspace_id = p_workspace_id for update;
  elsif p_source_kind = 'order' then
    -- a return order is a document only: no goods leave on it
    if exists (select 1 from public.customer_orders o
                where o.id = p_source_id and o.workspace_id = p_workspace_id and o.order_type = 'return') then
      raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
    end if;
    perform 1 from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id for update;
  end if;
  v_src := public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id);
  if v_src is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0
     or (select count(distinct e ->> 'line_id') from jsonb_array_elements(p_lines) e) <> jsonb_array_length(p_lines) then
    raise exception 'nothing to deliver from this source' using errcode = 'DKJ02';
  end if;
  v_day := public.goods_delivery_day(p_workspace_id, p_source_kind, p_source_id, p_day);
  if p_place_id is null then
    select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  elsif public.invoice_sale_place_eligible(p_workspace_id, p_place_id) then
    v_from := p_place_id;
  else
    raise exception 'goods are not sold from this place' using errcode = 'DKJ13',
      detail = coalesce((select sl.code from public.stock_locations sl
                          where sl.id = p_place_id and sl.workspace_id = p_workspace_id), '');
  end if;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- the items and what they are made of locked in id order, as every sale does
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from jsonb_array_elements(v_src) x where x ->> 'supply' = 'goods'), v_today);
  -- a stopped line leaves whole, and a stopped order in one delivery
  if p_source_kind = 'order' then
    perform public.order_delivery_policy_check(p_source_id, p_lines);
  end if;
  -- one delivery goes to one address, which it keeps as the document confirmed it
  v_went := public.goods_delivery_destination(p_workspace_id, p_source_kind, p_source_id, p_lines);
  -- the customer's code of each unit, where the customer asks for them: all lines are checked before one moves
  v_unit_codes := public.goods_delivery_unit_codes(p_workspace_id, p_source_kind, p_source_id, p_lines);
  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id,
                                       delivery_mode, ship_to, delivered_on, request_digest)
  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id,
          v_went ->> 'delivery_mode', v_went -> 'ship_to', v_day, v_digest);
  for r in select e from jsonb_array_elements(p_lines) e order by e ->> 'line_id' loop
    v_line_id := nullif(r ->> 'line_id', '')::uuid;
    v_qty := nullif(r ->> 'quantity', '')::numeric;
    select e into l from jsonb_array_elements(v_src) e
     where e ->> 'supply' = 'goods' and e #>> '{commercial,line_id}' = v_line_id::text;
    if l is null or v_qty is null or v_qty <= 0 then
      raise exception 'this line cannot be delivered' using errcode = 'DKJ02', detail = coalesce(r ->> 'line_id', '');
    end if;
    v_left := (l #>> '{commercial,quantity}')::numeric
      - coalesce((select g.delivered from public.goods_delivered(p_workspace_id, p_source_kind, p_source_id) g
                   where g.line_id = v_line_id), 0);
    -- an invoice issued before deliveries were on took its goods out at issue: nothing is left on it
    if exists (
         select 1 from public.stock_movements x
          where x.workspace_id = p_workspace_id and x.invoice_line_id = v_line_id
            and x.invoice_id = coalesce(v_invoice, (select i.invoice_id from public.customer_order_invoicings i
                                                     where p_source_kind = 'order' and i.workspace_id = p_workspace_id
                                                       and i.order_id = p_source_id))
            and x.reason = 'sale'
            and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)) then
      v_left := 0;
    end if;
    if v_qty > v_left then
      raise exception 'more than is left to deliver' using errcode = 'DKJ03',
        detail = v_line_id::text || ':' || trim_scale(greatest(v_left, 0))::text;
    end if;
    select * into v_item from public.services where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    if jsonb_typeof(v_units) = 'array' and v_qty <> (l #>> '{commercial,quantity}')::numeric then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = v_line_id::text;
    end if;
    v_named := v_lot is not null or coalesce(jsonb_typeof(v_units), '') = 'array';
    v_picked := null;
    v_composed := exists (select 1 from public.item_composition_in_use(v_item.id, v_var, v_today));
    if v_composed and coalesce(jsonb_typeof(r -> 'picks'), 'null') <> 'null' and r -> 'picks' <> '[]'::jsonb then
      -- a pick names lots or pieces of the item sold, and a composed one has none
      perform public.refuse('DKJ10', jsonb_build_object('line_id', v_line_id, 'pick', 1, 'reason', 'malformed'),
        'a composed item names no lots or pieces');
    elsif coalesce(jsonb_typeof(r -> 'picks'), 'null') <> 'null' and r -> 'picks' <> '[]'::jsonb then
      v_picked := public.goods_delivery_pick_parts(p_workspace_id, v_item, v_var, v_from, v_unit, v_qty, r -> 'picks', v_line_id);
      -- what was named never turns into the choice by expiry
      if coalesce(jsonb_array_length(v_picked), 0) = 0 then
        perform public.refuse('DKJ10', jsonb_build_object('line_id', v_line_id, 'pick', 1, 'reason', 'malformed'),
          'these picks name nothing that can leave');
      end if;
      -- what the document itself names stays: a pick may only say the same
      if v_named and v_picked is distinct from public.goods_delivery_pick_parts(p_workspace_id, v_item, v_var, v_from, v_unit, v_qty,
           case when jsonb_typeof(v_units) = 'array' then
             (select jsonb_agg(case when coalesce(u ->> 'piece_id', '') <> '' then jsonb_build_object('piece_id', u ->> 'piece_id')
                                    else jsonb_build_object('tag', u ->> 'tag') end) from jsonb_array_elements(v_units) u)
           else jsonb_build_array(jsonb_build_object('lot_id', v_lot, 'quantity', trim_scale(v_qty)::text)) end, v_line_id) then
        perform public.refuse('DKJ10', jsonb_build_object('line_id', v_line_id, 'pick', 1, 'reason', 'names_its_own'),
          'the document names what leaves on this line');
      end if;
    elsif not v_composed and coalesce(jsonb_typeof(v_units), '') <> 'array' and public.goods_delivery_by_piece(p_workspace_id, v_item) then
      perform public.refuse('DKJ11', jsonb_build_object('line_id', v_line_id, 'named', '0',
        'needed', trim_scale(public.stock_to_inventory(v_item.id, v_unit, v_qty))::text), 'name each piece that leaves');
    elsif v_composed then
      -- a component tracked piece by piece cannot be named here: the same refusal, with its name
      for v_other in
        select c.quantity, public.item_part_name(c.item_id, c.variant_id) as name
          from public.sold_components(v_item.id, v_var, v_unit, v_qty, v_today) c
          join public.services s on s.id = c.item_id
         where public.goods_delivery_by_piece(p_workspace_id, s)
         order by c.item_id limit 1
      loop
        raise exception 'name each piece that leaves' using errcode = 'DKJ11', hint = v_other.name,
          detail = jsonb_build_object('line_id', v_line_id, 'named', '0', 'needed', trim_scale(v_other.quantity)::text)::text;
      end loop;
    end if;
    v_lots := case when v_lot is not null then array[v_lot]
                   when v_picked is not null then array(select (x ->> 'lot_id')::uuid from jsonb_array_elements(v_picked) x) end;
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from, 'to', v_to,
                'invoice_line_id', case when v_invoice is not null then v_line_id end));
    v_parts := '[]'::jsonb;
    begin -- the stock part of the line: a shortage is told for all this delivery asks of the item (handler below)
    if v_composed then
      select coalesce(jsonb_agg(v_base - 'variant_id' || c.value order by c.ordinality), '[]'::jsonb) into v_parts
        from jsonb_array_elements(public.sold_line_parts(p_workspace_id, v_item.id, v_var, v_from, v_unit, v_qty, v_today)) with ordinality c;
    elsif v_picked is not null and not v_named then
      select jsonb_agg(v_base || x order by o) into v_parts from jsonb_array_elements(v_picked) with ordinality p (x, o);
    elsif v_item.tracking = 'none' or v_lot is not null then
      v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
        'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
    else
      v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
      if jsonb_typeof(v_units) = 'array' then
        -- the pieces named: each part is the lot its pieces carry
        select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                  'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
               bool_or(g.lot_id is null)
          into v_parts, v_fact
          from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                  from jsonb_array_elements(v_units) with ordinality u (value, o)
                  left join lateral (
                    select tu.lot_id from public.stock_tagged_units tu
                     where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                       and tu.id = coalesce(
                             case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                             (select tg.piece_id from public.stock_tags tg
                               where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                 and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                 group by p.lot_id) g;
        if v_fact::boolean then
          raise exception 'a named piece is not in stock' using errcode = 'DKG22', detail = v_line_id::text;
        end if;
      else
        -- the stock path's own choice: the earliest expiry first, a part per lot
        for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
          if t.lot_id is null then
            perform public.refuse('DKG03', public.stock_short_facts(v_item.id, v_from, v_inv_qty - t.quantity, v_inv_qty),
              'not enough in stock');
          end if;
          v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
            'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
        end loop;
      end if;
    end if;
    insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;
    insert into public.goods_delivery_line_codes (workspace_id, delivery_id, delivery_line_id, position, code)
    select p_workspace_id, v_delivery, v_dl, c.o, c.value
      from jsonb_array_elements_text(v_unit_codes -> v_line_id::text) with ordinality c (value, o);
    perform set_config('deskilo.invoice_links', case when v_invoice is not null then 'on' else 'off' end, true);
    -- the one place a delivery is named as a sale's document (stock_apply_lines refuses it from anyone else)
    perform set_config('deskilo.delivery_links', case when v_invoice is null then 'on' else 'off' end, true);
    v_moved := public.stock_apply_lines(p_workspace_id, v_actor.id,
      md5('delivery_sale:' || v_delivery::text || ':' || v_line_id::text)::uuid, v_parts, 'sale', now(),
      case when v_invoice is not null then jsonb_build_object('invoice_id', v_invoice)
           else jsonb_build_object('goods_delivery_id', v_delivery) end, 'generic');
    exception when sqlstate 'DKG03' then
      get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
      -- a shortage of another kind (goods packed in a unit) names no place: it passes as it is
      if coalesce(v_detail, '') not like '{%"place"%' then
        raise;
      end if;
      v_short := v_detail::jsonb;
      -- nothing of this delivery stays moved, so what its earlier lines took of the item is there, and is asked for too
      select coalesce(sum(m.quantity), 0) into v_taken
        from public.goods_delivery_lines dl
        join public.goods_delivery_movements gm on gm.delivery_line_id = dl.id
        join public.stock_movements m on m.id = gm.movement_id
       where dl.delivery_id = v_delivery and m.item_id = case when v_composed then (v_short ->> 'item_id')::uuid else v_item.id end
         and (v_composed or m.variant_id is not distinct from v_var)
         and m.from_location_id = v_from and (v_lots is null or m.lot_id = any (v_lots));
      v_short := v_short || jsonb_build_object(
        'have', trim_scale((v_short ->> 'have')::numeric + v_taken)::text,
        'asked', trim_scale((v_short ->> 'asked')::numeric + v_taken)::text);
      if v_hint <> '' then
        raise exception 'not enough in stock' using errcode = 'DKG03', detail = v_short::text, hint = v_hint;
      end if;
      perform public.refuse('DKG03', v_short, 'not enough in stock');
    end;
    perform set_config('deskilo.invoice_links', 'off', true);
    perform set_config('deskilo.delivery_links', 'off', true);
    insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
    select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    -- What moved is what the line says, however its parts were made; else nothing of the delivery stays. Six decimals, the
    -- finest a quantity is written in: a unit of three pieces does not divide exactly.
    select coalesce(sum((mv ->> 'quantity')::numeric), 0) into v_taken from jsonb_array_elements(v_moved) mv;
    if v_composed then
      -- each component against what the line takes of it
      select w.item_id, coalesce(g.quantity, 0) as named, w.quantity as needed into v_other
        from public.item_parts_on_day(v_item.id, v_var, public.stock_to_inventory(v_item.id, v_unit, v_qty), v_today) w
        left join (select (mv ->> 'item_id')::uuid as item_id, nullif(mv ->> 'variant_id', '')::uuid as variant_id,
                          sum((mv ->> 'quantity')::numeric) as quantity
                     from jsonb_array_elements(v_moved) mv group by 1, 2) g
          on g.item_id = w.item_id and g.variant_id is not distinct from w.variant_id
       where coalesce(g.quantity, 0) <> w.quantity
       limit 1;
      if found then
        perform public.refuse('DKJ11', jsonb_build_object('line_id', v_line_id, 'named', trim_scale(v_other.named)::text,
          'needed', trim_scale(v_other.needed)::text), 'another quantity would leave than the line delivers');
      end if;
    elsif round(v_taken, 6) <> round(public.stock_to_inventory(v_item.id, v_unit, v_qty), 6) then
      perform public.refuse('DKJ11', jsonb_build_object('line_id', v_line_id, 'named', trim_scale(round(v_taken, 6))::text,
        'needed', trim_scale(round(public.stock_to_inventory(v_item.id, v_unit, v_qty), 6))::text),
        'another quantity would leave than the line delivers');
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'line_id', v_line_id, 'quantity', trim_scale(v_qty)::text, 'left', trim_scale(v_left - v_qty)::text));
  end loop;
  return jsonb_build_object('delivery_id', v_delivery, 'replayed', false, 'delivered_on', v_day, 'lines', v_out);
end
$function$;
revoke execute on function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid, date, uuid) from public, anon;

-- restates 1043: 14 of 133 lines change
CREATE OR REPLACE FUNCTION public.invoice_credit_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_credit_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit public.invoices;
  v_invoice public.invoices;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := md5('invoice_credit_return:' || p_credit_id::text)::uuid;
  v_lines jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_moved jsonb;
  v_no integer := 0;
  c jsonb;
  m record;
  v_line text;
  v_qty numeric;
  v_credited numeric;
  v_sold numeric;
  v_reversed numeric;
  v_left numeric;
  v_take numeric;
  v_units jsonb;
  k record;
begin
  select * into v_credit from public.invoices where id = p_credit_id and workspace_id = p_workspace_id;
  select * into v_invoice from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_credit.credit_goods ->> 'to' = 'customer'
     or not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  -- the items, then the sales, each in id order: the order a return by the stock door and a void take them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm)
   order by x.id for update;
  for c in select e from jsonb_array_elements(v_credit.lines) e where e ->> 'supply' = 'goods' loop
    v_line := c #>> '{commercial,credits_line_id}';
    select (l #>> '{commercial,quantity}')::numeric into v_qty
      from jsonb_array_elements(v_invoice.lines) l where l #>> '{commercial,line_id}' = v_line;
    -- what the live credit notes of the invoice credited on this line, this one included
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) into v_credited
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and ci.credit_goods ->> 'to' is distinct from 'customer'
       and cl #>> '{commercial,credits_line_id}' = v_line;
    -- each component of the line comes back by the same share: a plain item is its own only one
    for k in
      select x.item_id, x.variant_id, bool_or(x.composition_id is not null) as composed
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       group by x.item_id, x.variant_id order by x.item_id, x.variant_id nulls first
    loop
    select coalesce(sum(x.quantity), 0),
           coalesce(sum((select sum(r.quantity) from public.stock_reversals r
                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id)), 0)
      into v_sold, v_reversed
      from public.stock_movements x
     where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id;
    v_left := least(v_sold, case when k.composed then round(v_sold * v_credited / v_qty, 6) else v_sold * v_credited / v_qty end) - v_reversed;
    continue when v_left <= 0;
    for m in
      select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
         and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id
       order by x.request_id, x.line_no, x.part
    loop
      exit when v_left <= 0;
      continue when m.still_out <= 0;
      v_take := least(m.still_out, v_left);
      v_units := null;
      if v_tags and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id) then
        -- pieces come back whole: the ones of this sale still at the customer, in id order
        v_take := floor(v_take);
        continue when v_take <= 0;
        select jsonb_agg(jsonb_build_object('piece_id', u.unit_id) order by u.unit_id) into v_units
          from (select mu.unit_id from public.stock_movement_units mu
                  join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                 where mu.movement_id = m.id and tu.location_id = m.to_location_id
                 order by mu.unit_id limit v_take::integer) u;
        continue when v_units is null;
        v_take := jsonb_array_length(v_units);
      end if;
      v_no := v_no + 1;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
        'from', m.to_location_id, 'to', coalesce((v_credit.credit_goods ->> 'location_id')::uuid, m.from_location_id),
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true,
        'invoice_line_id', c #>> '{commercial,line_id}', 'units', v_units)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object(
        'line_no', v_no, 'source', m.id, 'quantity', trim_scale(v_take)::text));
      v_left := v_left - v_take;
    end loop;
    end loop;
  end loop;
  if v_no = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_credit_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the credit note's return is recorded as the return it is, so the one bound counts it
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_credit:' || p_credit_id::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_credit_id,
                             'credit_of_invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
         'customer', (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return v_no;
end
$function$;
revoke execute on function public.invoice_credit_goods_return(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1066: 66 of 302 lines change
CREATE OR REPLACE FUNCTION public.counter_goods_return_v1(p_workspace_id uuid, p_request_id uuid, p_correction_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  e jsonb;
  w jsonb;
  s record;
  v_idx int := 0;
  v_line public.counter_receipt_lines;
  v_qty numeric;
  v_sold numeric;
  v_out numeric;
  v_need numeric;
  v_credit numeric;
  v_back numeric;
  v_left numeric;
  v_take numeric;
  v_to uuid;
  v_place public.stock_locations;
  v_asked jsonb := '[]'::jsonb;
  v_sales uuid[] := array[]::uuid[];
  v_seen uuid[] := array[]::uuid[];
  v_move jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_no int := 0;
  v_return uuid;
  v_moved jsonb;
  v_result jsonb;
  -- #4372: the pieces a line names, as the pieces the corrected sale line sold
  u jsonb;
  v_units jsonb;
  v_pid uuid;
  v_code text;
  v_named uuid[];
  v_all uuid[] := array[]::uuid[];
  v_here jsonb;
  -- a line made of others: what the returns of its sale brought back before, in the line's own unit
  v_composed boolean;
  v_before numeric;
  v_mine numeric;
  v_all_back jsonb := '{}'::jsonb;
  v_gone text;
  -- how much of a composed line can still come back, in the line's own unit
  v_can numeric;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageStock') then
    raise exception 'not allowed to take goods back into stock' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
  end if;
  if p_request_id is null or p_correction_id is null or coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) = 0 then
    perform public.refuse('DKL02', null, 'a return is recorded with a request id, the correction and its lines');
  end if;
  v_digest := md5(p_correction_id::text || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_goods_return', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_correction_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'correction' or v_rec.state <> 'finalized' then
    raise exception 'a return follows a finalized correction' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'correct_receipt');
  for e in select value from jsonb_array_elements(p_lines) loop
    v_idx := v_idx + 1;
    select * into v_line from public.counter_receipt_lines l
     where l.workspace_id = p_workspace_id and l.receipt_id = v_rec.id and l.id = nullif(e ->> 'corrects_line_id', '')::uuid;
    if v_line.id is null or v_line.id = any (v_seen) or (v_line.frozen ->> 'supply') <> 'goods' or v_line.item_id is null
       or v_line.frozen ->> 'kind' = 'deposit_return' then
      raise exception 'this is not a goods line of the correction' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'line_unknown')::text;
    end if;
    v_seen := v_seen || v_line.id;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'this quantity is not a quantity' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'quantity')::text;
    end if;
    v_qty := (e ->> 'quantity')::numeric;
    -- the line of the sale this line credits: its quantity, in its own unit, and what it took out of stock for it, in the
    -- item's; a quantity of the line is weighed by the two, as the sale weighed it
    select o.quantity into v_sold from public.counter_receipt_lines o
     where o.workspace_id = p_workspace_id and o.receipt_id = v_rec.corrects_receipt_id and o.id = v_line.corrects_line_id;
    select coalesce(sum(m.quantity), 0) into v_out from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
       and m.counter_line_id = v_line.corrects_line_id and m.reason = 'sale';
    if coalesce(v_sold, 0) <= 0 then
      v_out := 0;
    end if;
    v_need := case when v_out > 0 then round(v_qty * v_out / v_sold, 6) else 0 end;
    v_credit := case when v_out > 0 then round(v_line.quantity * v_out / v_sold, 6) else 0 end;
    -- per line of the correction: the line's own id is in the movement's links
    select coalesce(sum(m.quantity), 0) into v_back from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.id
       and m.counter_line_id = v_line.id and m.reason = 'return_in';
    v_composed := exists (select 1 from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
       and m.counter_line_id = v_line.corrects_line_id and m.reason = 'sale' and m.composition_id is not null);
    if v_composed then
      -- its components have quantities of their own: what came back is counted in the line's own unit
      select coalesce(sum((x ->> 'quantity')::numeric), 0) into v_mine
        from public.stock_returns b, jsonb_array_elements(b.result -> 'sold_lines') x
       where b.workspace_id = p_workspace_id and b.result ->> 'counter_receipt_id' = v_rec.id::text and x ->> 'line_id' = v_line.id::text;
      if v_qty > v_line.quantity - v_mine then
        raise exception 'more is taken back than the correction credits' using errcode = 'DKL08',
          detail = jsonb_build_object('line', v_idx, 'reason', 'return_beyond', 'left', trim_scale(greatest(v_line.quantity - v_mine, 0))::text)::text;
      end if;
      if jsonb_typeof(e -> 'units') = 'array' then
        raise exception 'a composed item names no pieces' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'piece')::text;
      end if;
    elsif v_qty > v_line.quantity or v_need > v_credit - v_back then
      raise exception 'more is taken back than the correction credits' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'return_beyond', 'left', trim_scale(
          case when v_out > 0 then least(v_line.quantity, greatest(round((v_credit - v_back) * v_sold / v_out, 6), 0))
               else v_line.quantity end)::text)::text;
    end if;
    v_to := coalesce(nullif(e ->> 'to_location_id', '')::uuid,
                     (select l.id from public.stock_locations l where l.workspace_id = p_workspace_id and l.code = 'MAIN' limit 1));
    if v_to is null then
      raise exception 'no place to put the goods back' using errcode = 'DKL07', detail = 'to_place';
    end if;
    -- #4372: the pieces that come back, named by tag or id: each one the sale line sold and still at the customer, once
    v_units := e -> 'units';
    v_named := array[]::uuid[];
    if v_units is not null and jsonb_typeof(v_units) <> 'null' then
      if jsonb_typeof(v_units) <> 'array' or jsonb_array_length(v_units) = 0 then
        raise exception 'name the pieces that come back' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'piece')::text;
      end if;
      for u in select value from jsonb_array_elements(v_units) loop
        v_code := public.stock_tag_normalize(u ->> 'tag');
        v_pid := case when u ->> 'piece_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                      then (u ->> 'piece_id')::uuid end;
        if v_pid is null and v_code is not null then
          select t.piece_id into v_pid from public.stock_tags t
           where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'active' and t.owner_kind = 'piece';
        end if;
        if v_pid is null or v_pid = any (v_all) or not exists (
             select 1 from public.stock_movement_units mu
               join public.stock_movements m on m.id = mu.movement_id and m.workspace_id = p_workspace_id
               join public.stock_tagged_units t on t.id = mu.unit_id and t.workspace_id = p_workspace_id
              where mu.workspace_id = p_workspace_id and mu.unit_id = v_pid
                and m.counter_receipt_id = v_rec.corrects_receipt_id and m.counter_line_id = v_line.corrects_line_id
                and m.reason = 'sale' and t.state = 'sold' and t.location_id = m.to_location_id
                -- the sale of this line is where the piece is now: no door brought it back from that sale (a piece back
                -- and sold again is at the customer by another sale), and it left the customer by no later movement
                and not exists (select 1 from public.stock_reversals r
                                   join public.stock_movement_units mr on mr.movement_id = r.movement_id and mr.workspace_id = p_workspace_id
                                  where r.workspace_id = p_workspace_id and r.source_movement_id = m.id and mr.unit_id = v_pid)
                and not exists (select 1 from public.stock_movement_units ml
                                   join public.stock_movements l on l.id = ml.movement_id and l.workspace_id = p_workspace_id
                                  where ml.workspace_id = p_workspace_id and ml.unit_id = v_pid
                                    and l.from_location_id = m.to_location_id and l.created_datetime > m.created_datetime)) then
          raise exception 'this piece was not sold on this line, or is back already' using errcode = 'DKL08',
            detail = jsonb_build_object('line', v_idx, 'reason', 'piece', 'tag', coalesce(v_code, u ->> 'piece_id'))::text;
        end if;
        v_named := v_named || v_pid;
        v_all := v_all || v_pid;
      end loop;
      if cardinality(v_named) <> v_need then
        raise exception 'name as many pieces as come back' using errcode = 'DKL08',
          detail = jsonb_build_object('line', v_idx, 'reason', 'piece', 'named', cardinality(v_named), 'quantity', trim_scale(v_need)::text)::text;
      end if;
    end if;
    v_sales := v_sales || v_line.corrects_line_id;
    v_asked := v_asked || jsonb_build_array(jsonb_build_object('line', v_idx, 'line_id', v_line.id, 'sale_line_id', v_line.corrects_line_id,
      'to', v_to, 'need', v_need::text, 'sold', v_sold::text, 'out', v_out::text, 'units', to_jsonb(v_named),
      'composed', v_composed, 'quantity', v_qty::text));
  end loop;
  -- the items, then the sale movements, each in id order: the order a return by the stock door takes them in. What is
  -- still out is read only now, the rows being locked
  perform 1 from public.services i
   where i.workspace_id = p_workspace_id
     and i.id in (select m.item_id from public.stock_movements m
                   where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
                     and m.counter_line_id = any (v_sales) and m.reason = 'sale')
   order by i.id for update;
  perform 1 from public.stock_movements m
   where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
     and m.counter_line_id = any (v_sales) and m.reason = 'sale'
   order by m.id for update;
  for w in select value from jsonb_array_elements(v_asked) loop
    v_idx := (w ->> 'line')::int;
    -- the place is a real one of this business: the answers the generic mode gave
    select * into v_place from public.stock_locations l
     where l.id = (w ->> 'to')::uuid and l.workspace_id = p_workspace_id and l.active;
    if v_place.id is null then
      raise exception 'line %: a move goes from one place of this business to another', v_idx using errcode = 'DKG05';
    end if;
    if public.stock_place_is_virtual(v_place.id) then
      perform public.stock_config_refuse(format('lines[%s]', v_idx - 1), 'reason_places');
    end if;
    v_need := (w ->> 'need')::numeric;
    v_sold := (w ->> 'sold')::numeric;
    v_out := (w ->> 'out')::numeric;
    v_left := v_need;
    v_composed := (w ->> 'composed')::boolean;
    v_gone := null;
    if v_composed then
      select coalesce(sum((x ->> 'quantity')::numeric), 0) into v_before
        from public.stock_returns b, jsonb_array_elements(b.result -> 'sold_lines') x
       where b.workspace_id = p_workspace_id and b.kind = 'customer' and x ->> 'sale_line_id' = w ->> 'sale_line_id';
      -- the share of each component: what all returns so far bring back less what the earlier ones did, so together they are
      -- the sale. A share that is out may round to a hair more than is out: then it is what is out.
      -- What can still come back of the line is what the scarcest component allows.
      select jsonb_object_agg(c.item_id::text || ':' || coalesce(c.variant_id::text, '-'), greatest(
               least(round((v_before + (w ->> 'quantity')::numeric) * c.quantity / v_sold, 6) - round(v_before * c.quantity / v_sold, 6),
                     case when (w ->> 'quantity')::numeric * c.quantity <= c.still_out * v_sold then c.still_out end), 0)),
             trunc(greatest(min(c.still_out * v_sold / c.quantity), 0), 6)
        into v_all_back, v_can
        from (select m.item_id, m.variant_id, sum(m.quantity) as quantity,
                     sum(m.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                                 where r.workspace_id = p_workspace_id and r.source_movement_id = m.id), 0)) as still_out
                from public.stock_movements m
               where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
                 and m.counter_line_id = (w ->> 'sale_line_id')::uuid and m.reason = 'sale'
               group by m.item_id, m.variant_id) c;
    end if;
    -- the sale's movements in the order the sale made them, each for what is still out on it
    for s in
      select m.id, m.item_id, m.variant_id, m.lot_id, m.to_location_id,
             m.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                     where r.workspace_id = p_workspace_id and r.source_movement_id = m.id), 0) as still_out
        from public.stock_movements m
       where m.workspace_id = p_workspace_id and m.counter_receipt_id = v_rec.corrects_receipt_id
         and m.counter_line_id = (w ->> 'sale_line_id')::uuid and m.reason = 'sale'
       order by m.line_no, m.part, m.id
    loop
      if v_composed then
        v_left := coalesce((v_all_back ->> (s.item_id::text || ':' || coalesce(s.variant_id::text, '-')))::numeric, 0);
      end if;
      continue when s.still_out <= 0 or v_left <= 0;
      v_here := null;
      if jsonb_array_length(w -> 'units') > 0 then
        -- #4372: from this movement, the named pieces it sold, and only those
        select coalesce(jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id), '[]'::jsonb) into v_here
          from public.stock_movement_units mu
         where mu.workspace_id = p_workspace_id and mu.movement_id = s.id
           and mu.unit_id in (select (x #>> '{}')::uuid from jsonb_array_elements(w -> 'units') x);
        continue when jsonb_array_length(v_here) = 0;
        v_take := least(s.still_out, jsonb_array_length(v_here));
      else
        v_take := least(s.still_out, v_left);
      end if;
      v_left := v_left - v_take;
      if v_composed then
        v_all_back := v_all_back || jsonb_build_object(s.item_id::text || ':' || coalesce(s.variant_id::text, '-'), v_left);
      end if;
      v_no := v_no + 1;
      v_move := v_move || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', s.item_id, 'variant_id', s.variant_id, 'lot_id', s.lot_id, 'from', s.to_location_id, 'to', v_place.id,
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true, 'counter_line_id', w ->> 'line_id',
        'units', v_here)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object('line_no', v_no, 'source', s.id,
        'quantity', trim_scale(v_take)::text, 'remaining', trim_scale(s.still_out - v_take)::text));
    end loop;
    if v_composed then
      select min(b.key) into v_gone from jsonb_each_text(v_all_back) b where b.value::numeric > 0;
      if v_gone is not null then
        raise exception 'these goods are not at the customer any more' using errcode = 'DKL08',
          detail = jsonb_build_object('line', v_idx, 'reason', 'already_back', 'left', trim_scale(v_can)::text)::text;
      end if;
    elsif v_need <= 0 or v_left > 0 then
      raise exception 'these goods are not at the customer any more' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'already_back', 'left', trim_scale(
          case when v_out > 0 then round((v_need - v_left) * v_sold / v_out, 6) else 0 end)::text)::text;
    end if;
  end loop;
  perform set_config('deskilo.counter_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_move, 'return_in', now(),
                                      jsonb_build_object('counter_receipt_id', v_rec.id), 'return');
  perform set_config('deskilo.counter_links', 'off', true);
  -- recorded as the return it is: one return, one reversal per sale movement, each naming the movement that brought it back
  v_return := md5('counter_return:' || p_request_id::text)::uuid;
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', v_digest, p_request_id, v_me, now(),
          -- what came back of each composed line, in the line's own unit, for the next return to count from
          coalesce((select jsonb_build_object('sold_lines', jsonb_agg(jsonb_build_object('line_id', x ->> 'line_id',
                             'sale_line_id', x ->> 'sale_line_id', 'quantity', x ->> 'quantity')))
                      from jsonb_array_elements(v_asked) x where (x ->> 'composed')::boolean having count(*) > 0), '{}'::jsonb)
          || jsonb_build_object('return_id', v_return, 'kind', 'customer', 'counter_receipt_id', v_rec.id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('counter_return_line:' || p_request_id::text || ':' || (x ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', x ->> 'source', 'quantity', x ->> 'quantity',
                     'remaining', x ->> 'remaining')
                     order by (x ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) x
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (x ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('counter_return_line:' || p_request_id::text || ':' || (x ->> 'source'))::uuid, 'customer',
         (x ->> 'source')::uuid, (mv ->> 'id')::uuid, (x ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) x
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (x ->> 'line_no')::int;
  v_result := jsonb_build_object('correction_id', v_rec.id, 'movements', jsonb_array_length(v_moved), 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_goods_return', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_goods_return_v1(uuid, uuid, uuid, jsonb) from public, anon;

-- What a line cost and how much of it is gone: a composed line by what was sold and by the cost of its components.
-- restates 1362: 26 of 52 lines change
CREATE OR REPLACE FUNCTION public.sales_contribution_left(p_workspace_id uuid, p_quote_id uuid, p_order_id uuid)
 RETURNS TABLE(line_id text, quantity numeric, known numeric, cost numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with chain (kind, id) as (
    select 'quote', p_quote_id where p_quote_id is not null
    union select 'order', p_order_id where p_order_id is not null
    union select 'invoice', c.invoice_id from public.customer_quote_conversions c
     where c.workspace_id = p_workspace_id and c.quote_id = p_quote_id
    union select 'invoice', i.invoice_id from public.customer_order_invoicings i
     where i.workspace_id = p_workspace_id and i.order_id = p_order_id
  ), moved as (
    select gl.line_id::text as line_id, m.quantity, m.lot_id, m.composition_id, c.kind, c.id, gl.id as part, gl.quantity as sold
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
      join public.stock_movements m on m.id = gm.movement_id
    union all
    select m.invoice_line_id::text, m.quantity, m.lot_id, m.composition_id, c.kind, c.id, null::uuid, null::numeric
      from chain c
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.invoice_id = c.id and m.reason = 'sale'
     where c.kind = 'invoice' and m.invoice_line_id is not null
       and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = m.id)
  ), made as (
    -- a line made of others is counted as what was sold, not as the sum of its components; its cost is theirs, and is
    -- known only when each of them has one
    select m.line_id, m.kind, m.id, m.part, m.sold, bool_and(l.id is not null) as known,
           sum(m.quantity * l.total_cost_minor / l.quantity_received) as cost
      from moved m
      left join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known'
     where m.composition_id is not null
     group by m.line_id, m.kind, m.id, m.part, m.sold
  ), gone as (
    select d.line_id, q.quantity, case when d.known then q.quantity else 0 end as known, case when d.known then d.cost else 0 end as cost
      from made d
     cross join lateral (
       select public.stock_to_inventory((x #>> '{stock,item_id}')::uuid, nullif(x #>> '{commercial,unit,code}', ''),
                coalesce(d.sold, (x #>> '{commercial,quantity}')::numeric)) as quantity
         from jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, d.kind, d.id)) x
        where x #>> '{commercial,line_id}' = d.line_id limit 1) q
    union all
    select m.line_id, m.quantity, case when l.id is not null then m.quantity else 0 end,
           coalesce(m.quantity * l.total_cost_minor / l.quantity_received, 0)
      from moved m
      left join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known'
     where m.composition_id is null
  )
  select g.line_id, sum(g.quantity), sum(g.known), sum(g.cost) from gone g group by g.line_id;
$function$;
revoke execute on function public.sales_contribution_left(uuid, uuid, uuid) from public, anon, authenticated;

-- The count shown on an item: a composed item has none, so nothing reads it as none left.
-- restates 0837: 2 of 49 lines change
CREATE OR REPLACE FUNCTION public.stock_movements_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left numeric;
  v_taken numeric;
begin
  insert into public.stock_balances (workspace_id, item_id, variant_id, lot_id, location_id, quantity)
  values (new.workspace_id, new.item_id, new.variant_id, new.lot_id, new.from_location_id, -new.quantity),
         (new.workspace_id, new.item_id, new.variant_id, new.lot_id, new.to_location_id, new.quantity)
  on conflict (item_id, variant_id, lot_id, location_id)
  do update set quantity = public.stock_balances.quantity + excluded.quantity;

  if not public.stock_place_is_virtual(new.from_location_id) then
    select b.quantity into v_left from public.stock_balances b
     where b.item_id = new.item_id and b.variant_id is not distinct from new.variant_id
       and b.lot_id is not distinct from new.lot_id
       and b.location_id = new.from_location_id;
    if v_left < 0 and (coalesce((public.setting_value(new.workspace_id, 'stock.allow_negative') #>> '{}')::boolean, false) = false
                          or new.lot_id is not null
                          or exists (select 1 from public.services s where s.id = new.item_id and s.tracking <> 'none')) then
      -- one line takes its goods in parts, and nothing of a refused request stays moved
      select coalesce(sum(m.quantity), 0) into v_taken from public.stock_movements m
       where m.workspace_id = new.workspace_id and m.request_id = new.request_id and m.id <> new.id
         and m.item_id = new.item_id and m.variant_id is not distinct from new.variant_id
         and m.from_location_id = new.from_location_id and (new.lot_id is null or m.lot_id = new.lot_id);
      perform public.refuse('DKG03', public.stock_short_facts(new.item_id, new.from_location_id,
        v_left + new.quantity + v_taken, new.quantity + v_taken), 'not that much on hand at this place');
    end if;
  end if;

  if coalesce(current_setting('deskilo.stock_count_edit', true), '') <> 'on' then
    -- the mirror is not an edit of the count
    perform set_config('deskilo.stock_count_edit', 'on', true);
    update public.services s
       set stock = case when public.item_is_composed(new.item_id) then null else greatest(0, floor(coalesce((
             select sum(b.quantity) from public.stock_balances b
               join public.stock_locations l on l.id = b.location_id
               join public.stock_location_kinds k on k.key = l.kind
              where b.item_id = new.item_id and not k.virtual), 0)))::int end
     where s.id = new.item_id;
    perform set_config('deskilo.stock_count_edit', '', true);
  end if;
  return null;
end;
$function$;
revoke execute on function public.stock_movements_apply() from public, anon, authenticated;


-- Saving a composition takes the count of the item away.
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_item_composition_v1(uuid, uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(\n  v_result := jsonb_build_object\('item_id', p_item_id,)$p$,
    $n$
  -- its count: none while it is made of others, and nothing on hand when it is an ordinary item again
  perform set_config('deskilo.stock_count_edit', 'on', true);
  update public.services s set stock = case when public.item_is_composed(s.id) then null else 0 end
   where s.id = p_item_id and (public.item_is_composed(s.id) or s.stock is null and exists (select 1 from public.stock_movements m where m.item_id = s.id));
  perform set_config('deskilo.stock_count_edit', '', true);\1$n$);
  if v_def is null then
    raise exception 'save_item_composition_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- The keys of the till.
do $patch$
declare
  v_def text := pg_get_functiondef('public.counter_till_stock_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$'quantity', coalesce\(b\.quantity, 0\),$p$,
    $n$'quantity', case when m.composed then m.enough else coalesce(b.quantity, 0) end,$n$);
  v_def := pg_temp.place_replace(v_def, $p$(and l\.kind <> 'in_transit'\) b on true)(\s*where s\.workspace_id = p_workspace_id and s\.active)$p$,
    $n$\1
      -- a composed item has no stock: the key says how many can be made, and nothing when that cannot be said
      cross join lateral (select public.item_is_composed(s.id) as composed, case when public.item_is_composed(s.id)
        and exists (select 1 from public.item_composition_in_use(s.id, null)) then public.item_enough_for(s.id, null) end as enough) m\2
       and (not m.composed or m.enough is not null)$n$);
  if v_def is null then
    raise exception 'counter_till_stock_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- What an order still needs.
do $patch$
declare
  v_def text := pg_get_functiondef('public.order_supply_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(where x\.e ->> 'supply' = 'goods' and x\.e ->> 'quantity' is not null)$p$,
    $n$\1
         -- a composed item is neither on hand nor bought: nothing is said of it
         and not exists (select 1 from public.item_composition_in_use(nullif(x.e ->> 'item_id', '')::uuid, nullif(x.e ->> 'variant_id', '')::uuid))$n$);
  if v_def is null then
    raise exception 'order_supply_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- What a delivery asks to be named.
do $patch$
declare
  v_def text := pg_get_functiondef('public.goods_delivery_facts_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(where s\.tracking <> 'none')(\), '\{\}'::jsonb\),)$p$,
    $n$\1
       -- a composed item has no lots or pieces to name
       and not exists (select 1 from public.item_composition_in_use(s.id, nullif(x #>> '{stock,variant_id}', '')::uuid))\2$n$);
  if v_def is null then
    raise exception 'goods_delivery_facts_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- A composed item is never low.
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_low_rows(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(where r\.workspace_id = p_workspace_id and r\.active)$p$,
    $n$\1
       and not exists (select 1 from public.item_composition_in_use(r.item_id, r.variant_id))$n$);
  if v_def is null then
    raise exception 'stock_low_rows: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- A composed item is not counted.
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_count_record_core(uuid, uuid, uuid, jsonb, text, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(if v_item\.id is null then raise exception 'not a stock item of this business' using errcode = 'DKG04'; end if;)$p$,
    $n$\1
  if exists (select 1 from public.item_composition_in_use(v_item.id, v_var)) then
    perform public.stock_config_refuse('item_id', 'composition_not_stocked');
  end if;$n$);
  if v_def is null then
    raise exception 'stock_count_record_core: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- Nor planned to be counted.
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_count_plan_save_v1(uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, $p$(\n  insert into public\.stock_count_plans \()$p$,
    $n$
  if exists (select 1 from unnest(v_items) i (id) where public.item_is_composed(i.id)) then
    perform public.stock_config_refuse('item_id', 'composition_not_stocked');
  end if;\1$n$);
  if v_def is null then
    raise exception 'stock_count_plan_save_v1: the place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;


-- An item composed before this day keeps no count either.
do $backfill$
begin
  perform set_config('deskilo.stock_count_edit', 'on', true);
  update public.services s set stock = null
   where s.stock is not null and s.id in (select c.item_id from public.item_compositions c) and public.item_is_composed(s.id);
  perform set_config('deskilo.stock_count_edit', '', true);
end $backfill$;

select public.set_deskilo_schema_version(1423);
