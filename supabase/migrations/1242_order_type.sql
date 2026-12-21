-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three columns of customer_orders, the kind with a default; customer_orders_v1 dropped and created again with one
--  more defaulted parameter; five keys more in the order's JSON; deliveries and invoices refuse a return order, which no
--  app of the last release can write. An app of the last release saves, lists and reads orders as before: every order it
--  writes is a sales order, and a save that sends no header keeps the kind.)
--
-- What kind an order is: a sales order, a return order, a project order or a retail order. Every order existing before
-- this file, every order made from a quote and every order saved without a kind is a sales order.
--
-- The kind is a fact of the order, filtered on and naming other rows, so it is three columns of customer_orders and not
-- a key of the revision's header store: order_type, returns_order_id (a return order names the order it takes goods
-- back from) and project_id (a project order names a project of the business). They are sent to
-- save_customer_order_draft_v1 as the header keys of the same names; customer_order_header_clean checks their shape and
-- takes them out of the header, and customer_order_type_set writes them on the order. The kind may change while the
-- order was never confirmed and is fixed from the first confirmation on: an amended draft keeps it.
--
-- A return order is a document in this round. It names a confirmed or invoiced order of the same customer; its lines
-- take back only lines of that order's revision in force, each no more than was delivered of it less what the other
-- return orders of that order still hold (a cancelled return order holds nothing). It is checked when its draft is
-- saved and again when it is confirmed, since another return order may have been confirmed in between. It is
-- confirmed, printed and cancelled as any order; deliver_goods_v1, prepare_order_invoice_v1 and
-- invoice_customer_order_v1 refuse it (DKQ11): receiving the goods back and the credit note are not built.
-- A project order is offered only where the project book is available: standalone invoicing on, the condition the
-- project pages use. A retail order has no rule of its own here.
-- All kinds share the order number series. The list filters by kind, its counts then counting that kind only.
--
-- Refusals: DKQ06 for a field that is missing or wrong (`order_type`, `returns_order_id`, `project_id`), DKQ03
-- `order_type` for a kind changed after the first confirmation, DKQ11 for a return order delivered or invoiced, DKQ12
-- for a return line that is not on the order returned or takes back more than is left (`line_<n>_line_id`,
-- `line_<n>_quantity`).

-- ── the kind of an order ─────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads an order reads its kind, as its other columns)
alter table public.customer_orders
  add column order_type text not null default 'sales' check (order_type in ('sales', 'return', 'project', 'retail')),
  add column returns_order_id uuid,
  add column project_id uuid,
  -- the order returned and the project are the business's own
  add constraint customer_orders_returns_order_fkey foreign key (workspace_id, returns_order_id)
    references public.customer_orders (workspace_id, id) on delete restrict,
  add constraint customer_orders_project_fkey foreign key (workspace_id, project_id)
    references public.freelance_projects (workspace_id, id) on delete restrict,
  add constraint customer_orders_return_names_order check ((order_type = 'return') = (returns_order_id is not null)),
  add constraint customer_orders_project_names_project check ((order_type = 'project') = (project_id is not null));
-- the return orders of one order are read whenever another is saved or confirmed
create index customer_orders_returns_idx on public.customer_orders (workspace_id, returns_order_id)
  where returns_order_id is not null;

-- ── the header keys of the kind ──────────────────────────────────────────────────────────────────────────────────────
-- The header [p_header] of an order of [p_workspace_id], cleaned: '{}' for none; refused (DKQ06) when it is no object,
-- names a key no step defined or gives a kind key of the wrong shape. The three keys of the order's kind (order_type,
-- returns_order_id, project_id) are checked here and returned out of the header: they are columns of the order, which
-- customer_order_type_set writes, so the revision's header never holds a second copy of them. A key sent as JSON null
-- is let through: the save reads it as the removal of that key (for a kind key: its default).
-- restates 1240
create or replace function public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_key text;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'order_type', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'order_type') <> 'string'
          or (p_header ->> 'order_type') not in ('sales', 'return', 'project', 'retail')) then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  if coalesce(p_header -> 'returns_order_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'returns_order_id') <> 'string' or (p_header ->> 'returns_order_id') !~ v_uuid) then
    raise exception 'the order returned is named by its identity' using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if coalesce(p_header -> 'project_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'project_id') <> 'string' or (p_header ->> 'project_id') !~ v_uuid) then
    raise exception 'the project is named by its identity' using errcode = 'DKQ06', detail = 'project_id';
  end if;
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header - 'order_type' - 'returns_order_id' - 'project_id';
end;
$fn$;
-- restating keeps the grants, and the lint asks every created function to say who may not run it
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

-- ── what a return order takes back ───────────────────────────────────────────────────────────────────────────────────
-- Refuses the lines [p_lines] of the return order [p_order] of [p_workspace_id] unless they take back what may be
-- taken back: the order returned is a confirmed or invoiced order of the same customer, held by the business and no
-- return order itself (DKQ06 `returns_order_id`); each line names a line of that order's revision in force
-- (DKQ12 `line_<n>_line_id`) and takes back no more than was delivered of it less what the other return orders of that
-- order still hold (DKQ12 `line_<n>_quantity`). Called by the save of the draft and by the confirmation; the lines are
-- already cleaned. Answers nothing.
create or replace function public.customer_order_return_check(p_workspace_id uuid, p_order public.customer_orders,
  p_lines jsonb)
returns void
language plpgsql set search_path = public as $fn$
declare
  v_src public.customer_orders;
  v_line record;
begin
  -- the order returned is the lock: two return orders of one order are checked one after the other, so together they
  -- never take back more than was delivered
  select * into v_src from public.customer_orders o
   where o.id = p_order.returns_order_id and o.workspace_id = p_workspace_id for update;
  if v_src.id is null or v_src.id = p_order.id or v_src.order_type = 'return'
     or v_src.status not in ('confirmed', 'invoiced') or v_src.subject_member_id <> p_order.subject_member_id then
    raise exception 'a return order names a confirmed or invoiced order of the same customer'
      using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  for v_line in
    with mine as (
      -- a line taken back twice in one order counts once, at its first place
      select e ->> 'line_id' as line_id, sum((e ->> 'quantity')::numeric) as quantity, min(x.pos) as pos
        from jsonb_array_elements(p_lines) with ordinality x(e, pos)
       group by e ->> 'line_id'),
    in_force as (
      select e ->> 'line_id' as line_id
        from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = v_src.id and r.status = 'confirmed' and r.superseded_at is null),
    -- what the other return orders still hold: the newest revision of each, an open amendment included, so a change
    -- not confirmed yet holds its quantities too; a cancelled one holds nothing
    elsewhere as (
      select e ->> 'line_id' as line_id, sum((e ->> 'quantity')::numeric) as quantity
        from public.customer_orders o
       cross join lateral (select r.lines from public.customer_order_revisions r
                            where r.order_id = o.id order by r.revision desc limit 1) newest
       cross join lateral jsonb_array_elements(newest.lines) e
       where o.workspace_id = p_workspace_id and o.returns_order_id = v_src.id and o.id <> p_order.id
         and o.status <> 'cancelled'
       group by e ->> 'line_id')
    select m.pos, m.quantity,
           exists (select 1 from in_force f where f.line_id = m.line_id) as on_order,
           coalesce((select g.delivered from public.goods_delivered(p_workspace_id, 'order', v_src.id) g
                      where g.line_id::text = m.line_id), 0)
             - coalesce((select w.quantity from elsewhere w where w.line_id = m.line_id), 0) as left_to_return
      from mine m
     order by m.pos
  loop
    if not v_line.on_order then
      raise exception 'a return takes back only lines of the order returned'
        using errcode = 'DKQ12', detail = 'line_' || v_line.pos || '_line_id';
    end if;
    if v_line.quantity > v_line.left_to_return then
      raise exception 'a return takes back no more than was delivered and not returned yet'
        using errcode = 'DKQ12', detail = 'line_' || v_line.pos || '_quantity';
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.customer_order_return_check(uuid, public.customer_orders, jsonb)
  from public, anon, authenticated;

-- ── the kind written on the order ────────────────────────────────────────────────────────────────────────────────────
-- The order [p_order] of [p_workspace_id] with the kind its draft is saved with: [p_header] as the client sent it (its
-- shape already cleaned), [p_lines] the draft's cleaned lines. A header naming order_type gives the whole kind, the
-- order or the project it leaves out being none; a header naming only returns_order_id or project_id changes that one;
-- no header keeps the kind. Refused: a return order without its order or another kind with one, a project order without
-- its project or another kind with one (DKQ06); a kind changed after the first confirmation (DKQ03 `order_type`); a
-- project order where the project book is off (DKQ06 `order_type`) or of a project the business does not hold (DKQ06
-- `project_id`). A return order's lines are then checked (customer_order_return_check). Answers the order as written.
create or replace function public.customer_order_type_set(p_workspace_id uuid, p_order public.customer_orders,
  p_header jsonb, p_lines jsonb)
returns public.customer_orders
language plpgsql set search_path = public as $fn$
declare
  v_type text := p_order.order_type;
  v_returns uuid := p_order.returns_order_id;
  v_project uuid := p_order.project_id;
  v_o public.customer_orders := p_order;
  v_changed boolean;
begin
  if p_header is not null and jsonb_typeof(p_header) = 'object' then
    if p_header ? 'order_type' then
      -- the kind is sent whole: what it does not name, it names none of
      v_type := coalesce(p_header ->> 'order_type', 'sales');
      v_returns := (p_header ->> 'returns_order_id')::uuid;
      v_project := (p_header ->> 'project_id')::uuid;
    else
      if p_header ? 'returns_order_id' then v_returns := (p_header ->> 'returns_order_id')::uuid; end if;
      if p_header ? 'project_id' then v_project := (p_header ->> 'project_id')::uuid; end if;
    end if;
  end if;
  if (v_type = 'return') <> (v_returns is not null) then
    raise exception 'a return order, and only a return order, names the order returned'
      using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if (v_type = 'project') <> (v_project is not null) then
    raise exception 'a project order, and only a project order, names its project'
      using errcode = 'DKQ06', detail = 'project_id';
  end if;
  v_changed := (v_type, v_returns, v_project) is distinct from (p_order.order_type, p_order.returns_order_id, p_order.project_id);
  if v_changed then
    if exists (select 1 from public.customer_order_revisions r where r.order_id = p_order.id and r.status = 'confirmed') then
      raise exception 'an order keeps its kind once it was confirmed' using errcode = 'DKQ03', detail = 'order_type';
    end if;
    if v_type = 'project' then
      if public.feature_effective(p_workspace_id, 'standaloneInvoicing') is not true then
        raise exception 'a project order needs the project book' using errcode = 'DKQ06', detail = 'order_type';
      end if;
      if not exists (select 1 from public.freelance_projects p where p.workspace_id = p_workspace_id and p.id = v_project) then
        raise exception 'unknown project' using errcode = 'DKQ06', detail = 'project_id';
      end if;
    end if;
  end if;
  -- the return is checked before the kind is written: an order the business does not hold is refused by the rule
  -- (DKQ06), never by the foreign key
  v_o.order_type := v_type;
  v_o.returns_order_id := v_returns;
  v_o.project_id := v_project;
  if v_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, p_lines);
  end if;
  if v_changed then
    update public.customer_orders
       set order_type = v_type, returns_order_id = v_returns, project_id = v_project
     where id = p_order.id returning * into v_o;
  end if;
  return v_o;
end;
$fn$;
revoke execute on function public.customer_order_type_set(uuid, public.customer_orders, jsonb, jsonb)
  from public, anon, authenticated;

-- ── the commands: the save writes the kind, the confirmation checks a return again, goods and invoices refuse it ────
-- Patched at their anchors rather than restated: each change is a few lines of a longer body.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the save writes the kind once the order and its draft are written, so a new order has its row to name
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)'::regprocedure),
    $o$  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
$o$,
    $n$  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
$n$);
  if v_def is null then raise exception '1242: save_customer_order_draft_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a return order is checked again: another one may have been confirmed since this draft was saved
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  v_dry := public.customer_quote_dry_run($o$,
    $n$  if v_o.order_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, v_rev.lines);
  end if;
  v_dry := public.customer_quote_dry_run($n$);
  if v_def is null then raise exception '1242: confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$    'origin_quote_id', o.origin_quote_id,
$o$,
    $n$    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
$n$);
  if v_def is null then raise exception '1242: customer_order_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  -- a return order delivers nothing, so it is never listed as having goods to deliver
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'goods_to_deliver', o.status in ('confirmed', 'invoiced') and exists ($o$,
    $n$    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists ($n$);
  if v_def is null then raise exception '1242: customer_order_json goods anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid)'::regprocedure),
    $o$    -- #4623 SO4: a confirmed or invoiced order delivers the lines of its revision in force
$o$,
    $n$    -- a return order is a document only: no goods leave on it
    if exists (select 1 from public.customer_orders o
                where o.id = p_source_id and o.workspace_id = p_workspace_id and o.order_type = 'return') then
      raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
    end if;
    -- #4623 SO4: a confirmed or invoiced order delivers the lines of its revision in force
$n$);
  if v_def is null then raise exception '1242: deliver_goods_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.prepare_order_invoice_v1(uuid, uuid, date, date)'::regprocedure),
    $o$  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
$o$,
    $n$  -- a return order is a document only: it is never invoiced
  if v_o.order_type = 'return' then
    raise exception 'a return order is not invoiced' using errcode = 'DKQ11';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
$n$);
  if v_def is null then raise exception '1242: prepare_order_invoice_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.invoice_customer_order_v1(uuid, uuid, integer, uuid, text)'::regprocedure),
    $o$  select * into v_done from public.customer_order_invoicings i where i.order_id = v_o.id;
$o$,
    $n$  -- a return order is a document only: it is never invoiced
  if v_o.order_type = 'return' then
    raise exception 'a return order is not invoiced' using errcode = 'DKQ11';
  end if;
  select * into v_done from public.customer_order_invoicings i where i.order_id = v_o.id;
$n$);
  if v_def is null then raise exception '1242: invoice_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the list: a filter by kind ───────────────────────────────────────────────────────────────────────────────────────
drop function if exists public.customer_orders_v1(uuid, text, boolean);
-- The orders of [p_workspace_id], newest first, those in [p_status] only when it is given and of the kind [p_type] only
-- when it is given. Without [p_counts] the answer is the array an app of the last release reads; with it,
-- {orders, counts}: one count per stored state over every order of the kind asked (all kinds when none is), so the
-- filter chips say how many each state holds whichever one is chosen. A state or a kind the server does not store is
-- refused (DKQ06 `status`, `order_type`).
-- restates 1240
create or replace function public.customer_orders_v1(p_workspace_id uuid, p_status text default null,
  p_counts boolean default false, p_type text default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_orders jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if p_status is not null and p_status not in ('draft', 'confirmed', 'invoiced', 'cancelled') then
    raise exception 'an order is draft, confirmed, invoiced or cancelled' using errcode = 'DKQ06', detail = 'status';
  end if;
  if p_type is not null and p_type not in ('sales', 'return', 'project', 'retail') then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  v_orders := coalesce((select jsonb_agg(public.customer_order_json(o) order by o.created_datetime desc, o.id)
                          from public.customer_orders o
                         where o.workspace_id = p_workspace_id and (p_status is null or o.status = p_status)
                           and (p_type is null or o.order_type = p_type)),
                       '[]'::jsonb);
  if p_counts is not true then
    return v_orders;
  end if;
  return jsonb_build_object('orders', v_orders, 'counts', (
    select jsonb_build_object(
             'draft', count(*) filter (where o.status = 'draft'),
             'confirmed', count(*) filter (where o.status = 'confirmed'),
             'invoiced', count(*) filter (where o.status = 'invoiced'),
             'cancelled', count(*) filter (where o.status = 'cancelled'))
      from public.customer_orders o
     where o.workspace_id = p_workspace_id and (p_type is null or o.order_type = p_type)));
end;
$fn$;
revoke execute on function public.customer_orders_v1(uuid, text, boolean, text) from public, anon;
grant execute on function public.customer_orders_v1(uuid, text, boolean, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1242);
