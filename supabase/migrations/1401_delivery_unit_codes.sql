-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column, one table, two keys on an order and on the facts of a delivery, and unit_codes on a delivered line. No
--  signature changes. An app of the last release delivers as before; only where a customer's code asks for one on each unit,
--  which nobody can switch on from that app, a delivery without them is refused with the code of a refused pick.)
--
-- The customer's code on each unit: what a customer wants to read on every unit it receives.
--
--   * A customer's preferred code may ask for it (customer_item_codes.per_unit).
--   * A delivered line then names as many codes as it delivers units (unit_codes), and nothing moves without them.
--   * They stand on their delivery (goods_delivery_line_codes). They are the customer's own numbering: any text, never one of
--     our codes (item_codes) or tags (stock_tags), and nothing looks one up.
--   * An order and the facts of a delivery say how many codes a line needs and which ones left.
-- Refusals: DKG11 at the field per_unit (needs_preferred); DKJ10 with the line, the place of the code in its list (pick) and
-- one of the reasons unit_codes_not_asked, unit_codes_malformed, unit_codes_not_whole, unit_codes_count, unit_code_empty,
-- unit_code_too_long and unit_code_twice.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── a code may ask for one on each unit ─────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.customer_item_codes
  add column per_unit boolean not null default false,
  -- only the preferred code is looked up for a line: on another one the question would never be asked
  add constraint customer_item_codes_per_unit check (not per_unit or preferred);
comment on column public.customer_item_codes.per_unit is
  'Each unit delivered to this customer bears a code of its own, which the delivery names.';

-- save_customer_item_code_v1: takes per_unit; left out it stays as it was
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_item_code_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_active boolean;$o$, $n$  v_active boolean;
  v_per_unit boolean;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));$o$,
    $n$  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));
  v_per_unit := public.stock_config_bool(p_code, 'per_unit', 'per_unit', coalesce(v_old.per_unit, false));$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if v_preferred and v_active and exists ($o$,
    $n$  -- only the preferred code is looked up for a line, so only that one can ask for a code on each unit
  if v_per_unit and not v_preferred then perform public.stock_config_refuse('per_unit', 'needs_preferred'); end if;
  if v_preferred and v_active and exists ($n$);
  v_def := pg_temp.anchor_replace(v_def, $o$variant_id, unit, code, kind, preferred, active)$o$,
    $n$variant_id, unit, code, kind, preferred, active, per_unit)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_text, v_kind, v_preferred, v_active)$o$, $n$v_text, v_kind, v_preferred, v_active, v_per_unit)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$preferred = v_preferred, active = v_active,$o$,
    $n$preferred = v_preferred, active = v_active, per_unit = v_per_unit,$n$);
  if v_def is null then
    raise exception '1401: a save_customer_item_code_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_item_codes_v1: says it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.customer_item_codes_v1(uuid, uuid, uuid)'::regprocedure),
    $o$'preferred', c.preferred, 'active', c.active,$o$, $n$'preferred', c.preferred, 'per_unit', c.per_unit, 'active', c.active,$n$);
  if v_def is null then
    raise exception '1401: the customer_item_codes_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the codes of the units delivered ────────────────────────────────────────────────────────────────────────────────
-- what the table below refers to: a code stands on a line of its own delivery, never of another one
alter table public.goods_delivery_lines add constraint goods_delivery_lines_delivery_id_id_key unique (delivery_id, id);

create table public.goods_delivery_line_codes (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  delivery_id uuid not null,
  delivery_line_id uuid not null,
  -- 1, 2, 3 ... as they were read
  position integer not null check (position >= 1),
  code text not null check (code = btrim(code) and char_length(code) between 1 and 96),
  primary key (delivery_line_id, position),
  constraint goods_delivery_line_codes_once unique (delivery_id, code),
  foreign key (workspace_id, delivery_id) references public.goods_deliveries (workspace_id, id) on delete cascade,
  foreign key (delivery_id, delivery_line_id) references public.goods_delivery_lines (delivery_id, id) on delete cascade
);
select public.ensure_system_columns('goods_delivery_line_codes');
-- read as the delivered lines are (goods_delivery_lines_select: issueInvoices or viewFinances); only the delivery writes
select public.ensure_table_guards('public.goods_delivery_line_codes', array['issueInvoices', 'viewFinances'], null);
comment on table public.goods_delivery_line_codes is
  'The customer''s own code of each unit a delivered line took. A record of the delivery: no code or tag of the business, and nothing looks one up.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_delivery_line_codes', null);
-- END EXPORT TABLE ROWS

-- ── which lines ask, and what a delivery names ──────────────────────────────────────────────────────────────────────
-- the customer's preferred code in use for an item, a variant and a unit: the one of the unit, else the one without a unit.
-- The ids come as the texts a document's line keeps.
create function public.customer_item_code_for_line(p_workspace_id uuid, p_customer_id uuid, p_item_id text, p_variant_id text, p_unit text)
returns setof public.customer_item_codes language sql stable security definer set search_path = public as $fn$
  select c.*
    from public.customer_item_codes c
   where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.preferred and c.active
     and c.item_id::text = p_item_id and c.variant_id::text is not distinct from nullif(p_variant_id, '')
     and (c.unit is null or c.unit = p_unit)
   order by c.unit nulls last limit 1
$fn$;
revoke execute on function public.customer_item_code_for_line(uuid, uuid, text, text, text) from public, anon, authenticated;

-- document_lines_customer_code: chooses through the function above, so that the code printed on a line is the one a
-- delivery asks
create or replace function public.document_lines_customer_code(p_workspace_id uuid, p_customer_id uuid, p_lines jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_build_object('code', c.code, 'kind', c.kind)), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   cross join lateral public.customer_item_code_for_line(p_workspace_id, p_customer_id, e ->> 'item_id', e ->> 'variant_id',
                                                         e #>> '{unit,code}') c
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$fn$;
revoke execute on function public.document_lines_customer_code(uuid, uuid, jsonb) from public, anon, authenticated;

-- The goods lines of a document whose units bear the customer's codes, as the codes say it today: the line, its item and
-- unit, and the unit that is counted (null: the item's inventory unit). None while the function is off, and none for a
-- document made out to somebody who is no customer.
create function public.goods_delivery_unit_codes_asked(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (line_id text, item_id uuid, line_unit text, code_unit text)
language sql stable security definer set search_path = public as $fn$
  select x #>> '{commercial,line_id}', c.item_id, nullif(x #>> '{commercial,unit,code}', ''), c.unit
    from (select case p_source_kind
                   when 'invoice' then (select i.member_id from public.invoices i where i.id = p_source_id and i.workspace_id = p_workspace_id)
                   when 'quote' then (select q.subject_member_id from public.customer_quotes q where q.id = p_source_id and q.workspace_id = p_workspace_id)
                   when 'order' then (select o.subject_member_id from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id)
                 end as customer_id) s
   cross join lateral jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id)) x
   cross join lateral public.customer_item_code_for_line(p_workspace_id, s.customer_id, x #>> '{stock,item_id}', x #>> '{stock,variant_id}',
                                                         x #>> '{commercial,unit,code}') c
   where x ->> 'supply' = 'goods' and c.per_unit and public.customer_item_codes_on(p_workspace_id)
$fn$;
revoke execute on function public.goods_delivery_unit_codes_asked(uuid, text, uuid) from public, anon, authenticated;

-- The codes [p_lines] of a delivery name, by line and in their order, checked before anything moves: a line that asks for
-- them names one per unit, no other line names any, and none comes twice in the delivery. A refusal says the line and the
-- place of the code in its list. A line without a quantity is left to deliver_goods_v1, which refuses it.
create function public.goods_delivery_unit_codes(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_out jsonb := '{}'::jsonb;
  v_seen text[] := '{}';
  v_line jsonb;
  v_sent jsonb;
  v_codes text[];
  v_code text;
  v_qty numeric;
  v_needed numeric;
  v_no integer;
  v_reason text;
  v_more jsonb;
  e jsonb;
  r record;
begin
  for r in select l.value as line, a.*
             from jsonb_array_elements(p_lines) l
             left join public.goods_delivery_unit_codes_asked(p_workspace_id, p_source_kind, p_source_id) a
               on a.line_id = nullif(l.value ->> 'line_id', '')::uuid::text
            order by l.value ->> 'line_id' loop
    v_line := jsonb_build_object('line_id', nullif(r.line ->> 'line_id', '')::uuid);
    v_sent := case when coalesce(jsonb_typeof(r.line -> 'unit_codes'), 'null') = 'null' then '[]'::jsonb else r.line -> 'unit_codes' end;
    if r.line_id is null then
      if v_sent <> '[]'::jsonb then
        perform public.refuse('DKJ10', v_line || '{"pick": 1, "reason": "unit_codes_not_asked"}', 'no codes are asked for on this line');
      end if;
      continue;
    end if;
    v_qty := nullif(r.line ->> 'quantity', '')::numeric;
    continue when v_qty is null or v_qty <= 0;
    if jsonb_typeof(v_sent) <> 'array' then
      perform public.refuse('DKJ10', v_line || '{"pick": 1, "reason": "unit_codes_malformed"}', 'the codes of the units are a list of texts');
    end if;
    -- a code of a unit is chosen for lines in that unit alone, so their quantity counts it already; rounded as deliver_goods_v1
    -- rounds what moves, since a unit of three pieces does not divide exactly
    v_needed := round(case when r.code_unit is not null then v_qty else public.stock_to_inventory(r.item_id, r.line_unit, v_qty) end, 6);
    if v_needed <> trunc(v_needed) then
      perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', 1, 'reason', 'unit_codes_not_whole', 'needed', trim_scale(v_needed)::text),
        'a part of a unit bears no code');
    end if;
    if jsonb_array_length(v_sent) <> v_needed then
      perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', 1, 'reason', 'unit_codes_count',
        'named', jsonb_array_length(v_sent)::text, 'needed', trim_scale(v_needed)::text), 'each unit bears a code of its own');
    end if;
    v_no := 0;
    v_codes := '{}';
    for e in select value from jsonb_array_elements(v_sent) loop
      v_no := v_no + 1;
      v_code := btrim(e #>> '{}');
      v_reason := case when jsonb_typeof(e) <> 'string' then 'unit_codes_malformed'
                       when v_code = '' then 'unit_code_empty'
                       when char_length(v_code) > 96 then 'unit_code_too_long'
                       when v_code = any (v_seen) then 'unit_code_twice' end;
      if v_reason is not null then
        v_more := case when v_reason = 'unit_code_twice' then jsonb_build_object('code', v_code) else '{}'::jsonb end;
        perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', v_no, 'reason', v_reason) || v_more,
          'this code cannot stand on a unit of the delivery');
      end if;
      v_seen := v_seen || v_code;
      v_codes := v_codes || v_code;
    end loop;
    v_out := v_out || jsonb_build_object(r.line_id, to_jsonb(v_codes));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.goods_delivery_unit_codes(uuid, text, uuid, jsonb) from public, anon, authenticated;

-- deliver_goods_v1: the codes are checked before the delivery is written, and stand on their lines
do $patch$
declare
  v_def text := pg_get_functiondef('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid, date, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_lots uuid[];$o$, $n$  v_lots uuid[];
  v_unit_codes jsonb;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  insert into public.goods_deliveries (id, workspace_id,$o$,
    $n$  -- the customer's code of each unit, where the customer asks for them: all lines are checked before one moves
  v_unit_codes := public.goods_delivery_unit_codes(p_workspace_id, p_source_kind, p_source_id, p_lines);
  insert into public.goods_deliveries (id, workspace_id,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;$o$,
    $n$    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;
    insert into public.goods_delivery_line_codes (workspace_id, delivery_id, delivery_line_id, position, code)
    select p_workspace_id, v_delivery, v_dl, c.o, c.value
      from jsonb_array_elements_text(v_unit_codes -> v_line_id::text) with ordinality c (value, o);$n$);
  if v_def is null then
    raise exception '1401: a deliver_goods_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── what is read back ───────────────────────────────────────────────────────────────────────────────────────────────
-- Two keys beside the lines of a document. unit_codes, by line: how many codes one unit of the line needs and which unit
-- they count, as the customer asks today; there only when a line asks. delivered_unit_codes, by line: the codes of each
-- delivery in their order; there only when some were recorded, also after the function was switched off, because they are a
-- record. A line whose unit no longer converts has no entry instead of stopping the reading.
create function public.goods_delivery_unit_codes_json(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_strip_nulls(jsonb_build_object(
    'unit_codes', (select jsonb_object_agg(a.line_id, jsonb_build_object(
                            'codes_per_unit', case when a.code_unit is not null then '1' else trim_scale(round(f.num::numeric / f.den, 6))::text end,
                            'unit', coalesce(a.code_unit, s.inventory_unit)))
                     from public.goods_delivery_unit_codes_asked(p_workspace_id, p_source_kind, p_source_id) a
                     join public.services s on s.id = a.item_id
                     left join lateral public.unit_factor(p_workspace_id, a.item_id, a.line_unit, s.inventory_unit) f on true
                    where a.code_unit is not null or f.num is not null),
    'delivered_unit_codes', (select jsonb_object_agg(z.line_id, z.entries)
      from (select y.line_id, jsonb_agg(jsonb_build_object('delivery_id', y.id, 'delivered_on', y.day, 'codes', y.codes)
                                        order by y.day, y.delivered_at, y.id) as entries
              from (select gl.line_id, d.id, d.delivered_at,
                           coalesce(d.delivered_on, (d.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day,
                           jsonb_agg(k.code order by k.position) as codes
                      from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
                      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
                      join public.workspaces w on w.id = d.workspace_id
                      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
                      join public.goods_delivery_line_codes k on k.delivery_line_id = gl.id
                     group by gl.line_id, d.id, w.timezone) y
             group by y.line_id) z)))
$fn$;
revoke execute on function public.goods_delivery_unit_codes_json(uuid, text, uuid) from public, anon, authenticated;

-- customer_order_json and goods_delivery_facts_v1, the two readers of what left: both keys beside it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$public.goods_delivery_tracking(o.workspace_id, 'order', o.id))$o$,
    $n$public.goods_delivery_tracking(o.workspace_id, 'order', o.id))
              -- the customer's codes of the units: how many a line needs today, and which ones left
              || public.goods_delivery_unit_codes_json(o.workspace_id, 'order', o.id)$n$);
  if v_def is null then
    raise exception '1401: the customer_order_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.goods_delivery_facts_v1(uuid, text, uuid)'::regprocedure),
    $o$public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id));$o$,
    $n$public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id))
    || public.goods_delivery_unit_codes_json(p_workspace_id, p_source_kind, p_source_id);$n$);
  if v_def is null then
    raise exception '1401: the goods_delivery_facts_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1401);
