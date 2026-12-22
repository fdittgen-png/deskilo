-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, two settings, four new functions the app calls, one key on each order's JSON and one optional key in an
--  order's header and in a document's line. No signature changes. An app of the last release delivers as before while
--  nothing is stopped; a delivery that a stop refuses is told in its generic words.)
--
-- A business allows or stops partial deliveries: for everybody, a customer group, a customer, an order or one line.
--   * A policy is a word (partial_delivery, delivery_charges) that is allowed, stopped or left to the level above it.
--     The most specific level that says something wins: line, order, customer, group, the business's setting, else the
--     setting's default, which allows. delivery_charges is accepted and answered, and nothing acts on it yet.
--   * The order's and the line's word is the key policies of the revision's header and of its lines, frozen with the
--     revision: the one in force counts. The words of the customer, the group and the business are read on the day of the
--     delivery, so a stop set after the confirmation holds for what is still to deliver.
--   * A stopped line leaves with everything that is left of it (DKJ05). When the order itself is stopped, one delivery
--     takes every line that still has something left, except the lines that allow a part by their own word (DKJ06).
--     Only deliveries of an order are held to it; those of a quote and of an invoice are as they were.
--   * customer_order_json tells delivery: the state of the order (none, partial, complete) and per line what is ordered,
--     delivered and left, whether a part may leave, and which level says so. order_backlog_v1 lists every line of the
--     business's orders with something left.
-- Who may: a customer's and a group's policy, whoever manages the billing customers, in the app (billing_manage_guard:
-- DKN01, DKU02); an order's and a line's, whoever saves the order; the business's, whoever changes its settings.
-- Refusals: DKJ05 a part of a stopped line (detail <line>:<left>); DKJ06 lines missing from the one delivery of a stopped
-- order (detail <line>:<left>, separated by commas); DKQ06 policies and line_<n>_policies of a wrong shape; DKU04 no such
-- customer; DKU12 no such group.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sales.partial_delivery', 'bool', 'true'::jsonb, null, null, '', 'billing', array['workspace'], 'workspaceSettings', null, true, null, 'deliver_goods_v1 (sales_policy_effective)', 'Whether an order may be delivered in parts. Off: an order leaves in one delivery with everything that is left of it, unless its group, its customer, the order or one of its lines says otherwise.'),
('sales.delivery_charges', 'bool', 'true'::jsonb, null, null, '', 'billing', array['workspace'], 'workspaceSettings', null, false, null, 'sales_policy_effective', 'Whether an order is charged for its delivery. Nothing is charged by it yet.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the words of a group and of a customer ──────────────────────────────────────────────────────────────────────────
create table public.sales_policy_overrides (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  scope text not null check (scope in ('group', 'customer')),
  customer_group_id uuid,
  member_id uuid,
  policy text not null check (policy in ('partial_delivery', 'delivery_charges')),
  allowed boolean not null,
  -- the scope names the one identity the row has
  check ((scope = 'group') = (customer_group_id is not null) and (scope = 'customer') = (member_id is not null)),
  foreign key (workspace_id, customer_group_id) references public.customer_groups (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('sales_policy_overrides');
select public.ensure_table_guards('public.sales_policy_overrides',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
-- read through sales_policies_v1 and the orders alone: a direct read gives no row to anybody
drop policy sales_policy_overrides_select on public.sales_policy_overrides;
create unique index sales_policy_overrides_group on public.sales_policy_overrides (workspace_id, customer_group_id, policy)
  where customer_group_id is not null;
create unique index sales_policy_overrides_customer on public.sales_policy_overrides (workspace_id, member_id, policy)
  where member_id is not null;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('sales_policy_overrides', null);
-- END EXPORT TABLE ROWS

-- ── the policies an order or a line carries ─────────────────────────────────────────────────────────────────────────
-- Whether [p_policies] may be stored: nothing, or an object of the known policies, each on, off or null (inherit).
create or replace function public.sales_policies_valid(p_policies jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select case
    when p_policies is null or p_policies = 'null'::jsonb then true
    when jsonb_typeof(p_policies) <> 'object' then false
    else not exists (select 1 from jsonb_each(p_policies) e
                      where e.key not in ('partial_delivery', 'delivery_charges')
                         or jsonb_typeof(e.value) not in ('boolean', 'null'))
  end;
$fn$;
revoke execute on function public.sales_policies_valid(jsonb) from public, anon, authenticated;

-- [p_policies] as they are stored: only the ones that say something, null when none does.
create or replace function public.sales_policies_clean(p_policies jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_policies) = 'object' then nullif(jsonb_strip_nulls(p_policies), '{}'::jsonb) end;
$fn$;
revoke execute on function public.sales_policies_clean(jsonb) from public, anon, authenticated;

-- ── which level wins ────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_policy] is allowed for the member [p_member_id], given the policies its order and one of its lines carry
-- (null: none), and the level that says so: line, order, customer, group, workspace or default. Only a billing customer
-- has a word of its own or of its group.
create or replace function public.sales_policy_effective(p_workspace_id uuid, p_policy text, p_member_id uuid,
  p_order_policies jsonb, p_line_policies jsonb)
returns table (allowed boolean, source text)
language sql stable security definer set search_path = public as $fn$
  select l.allowed, l.source
    from (
      select 1 as level, (p_line_policies ->> p_policy)::boolean as allowed, 'line' as source
      union all
      select 2, (p_order_policies ->> p_policy)::boolean, 'order'
      union all
      select case when v.scope = 'customer' then 3 else 4 end, v.allowed, v.scope
        from public.members m
        join public.sales_policy_overrides v on v.workspace_id = m.workspace_id
         and (v.member_id = m.id or v.customer_group_id = m.customer_group_id)
       where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'customer' and v.policy = p_policy
      union all
      select 5, (public.setting_value(p_workspace_id, 'sales.' || p_policy) #>> '{}')::boolean,
             case when public.setting_origin(p_workspace_id, 'sales.' || p_policy) = 'default' then 'default' else 'workspace' end
    ) l
   where l.allowed is not null
   order by l.level
   limit 1;
$fn$;
revoke execute on function public.sales_policy_effective(uuid, text, uuid, jsonb, jsonb) from public, anon, authenticated;

-- Each policy at the scope [p_scope] (workspace, group or customer) with the identity [p_id]: own (what that scope itself
-- says, null when it inherits), allowed and source. The scope's identity is the caller's to have checked.
create or replace function public.sales_policies_json(p_workspace_id uuid, p_scope text, p_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_object_agg(k.policy, jsonb_build_object('own', o.allowed,
           'allowed', case when p_scope = 'group' then coalesce(o.allowed, e.allowed) else e.allowed end,
           'source', case when p_scope = 'group' and o.allowed is not null then 'group' else e.source end))
    from (values ('partial_delivery'), ('delivery_charges')) k (policy)
    left join public.sales_policy_overrides o on o.workspace_id = p_workspace_id and o.policy = k.policy
     and o.scope = p_scope and coalesce(o.member_id, o.customer_group_id) = p_id
    -- a group has no customer to ask for: without a word of its own it is the business's
   cross join lateral public.sales_policy_effective(p_workspace_id, k.policy,
     case when p_scope = 'customer' then p_id end, null, null) e;
$fn$;
revoke execute on function public.sales_policies_json(uuid, text, uuid) from public, anon, authenticated;

-- ── reading and writing ─────────────────────────────────────────────────────────────────────────────────────────────
-- The policies of the business (scope workspace), of one of its groups or of one of its customers, each with what the
-- scope itself says and what holds there. Read by whoever reads the billing customers or the orders (DKN01). A member who
-- is no billing customer has the business's.
create or replace function public.sales_policies_v1(p_workspace_id uuid, p_scope text, p_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not (public.billing_customers_readable(p_workspace_id) or public.customer_orders_readable(p_workspace_id)) then
    raise exception 'reading the sales policies needs the right to read customers or orders' using errcode = 'DKN01';
  end if;
  if p_scope is null or p_scope not in ('workspace', 'group', 'customer') then
    raise exception 'a sales policy is the business''s, a group''s or a customer''s' using errcode = '22023';
  end if;
  if p_scope = 'group' and not exists (select 1 from public.customer_groups g
                                        where g.id = p_id and g.workspace_id = p_workspace_id) then
    raise exception 'unknown customer group' using errcode = 'DKU12';
  end if;
  if p_scope = 'customer' and not exists (select 1 from public.members m
                                           where m.id = p_id and m.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$fn$;
revoke execute on function public.sales_policies_v1(uuid, text, uuid) from public, anon;
grant execute on function public.sales_policies_v1(uuid, text, uuid) to authenticated;

-- Allows ([p_allowed] true) or stops (false) the policy [p_policy] for a group or a customer of the business, or leaves it
-- to the level above (null). Answers what sales_policies_v1 then says of it. Sent again it changes nothing more.
create or replace function public.set_sales_policy_v1(p_workspace_id uuid, p_scope text, p_id uuid, p_policy text,
  p_allowed boolean)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_scope is null or p_scope not in ('group', 'customer') or p_policy is null
     or p_policy not in ('partial_delivery', 'delivery_charges') then
    raise exception 'a known sales policy is set on a group or a customer' using errcode = '22023';
  end if;
  -- the group or the customer is the lock: two changes of one policy take turns
  if p_scope = 'group' then
    perform 1 from public.customer_groups g where g.id = p_id and g.workspace_id = p_workspace_id for update;
    if not found then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
  else
    perform 1 from public.members m
     where m.id = p_id and m.workspace_id = p_workspace_id and m.status = 'customer' for update;
    if not found then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  end if;
  if p_allowed is null then
    delete from public.sales_policy_overrides o
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
  else
    update public.sales_policy_overrides o set allowed = p_allowed
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
    if not found then
      insert into public.sales_policy_overrides (workspace_id, scope, customer_group_id, member_id, policy, allowed)
      values (p_workspace_id, p_scope, case when p_scope = 'group' then p_id end, case when p_scope = 'customer' then p_id end,
              p_policy, p_allowed);
    end if;
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$fn$;
revoke execute on function public.set_sales_policy_v1(uuid, text, uuid, text, boolean) from public, anon;
grant execute on function public.set_sales_policy_v1(uuid, text, uuid, text, boolean) to authenticated;

-- ── what an order still has to deliver ──────────────────────────────────────────────────────────────────────────────
-- The delivery of order [o], by its revision in force: state (none, partial or complete) and its goods lines in order,
-- each with ordered, delivered and left, allowed and source (may a part of it leave, and which level says so) and together
-- (true: it leaves with every other line of the order that says so). Null where the business delivers no goods on their
-- own, and for an order that delivers none: a draft, a cancelled one, a return, one without goods.
create or replace function public.customer_order_delivery(o public.customer_orders)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with lines as (
    select x.pos, g.line_id, (x.e ->> 'quantity')::numeric as ordered, g.quantity_left as still,
           -- goods that left with the invoice are no delivery, so what is not left counts as delivered too
           greatest(coalesce(d.delivered, 0), (x.e ->> 'quantity')::numeric - g.quantity_left) as delivered,
           p.allowed, p.source, not p.allowed and not whole.allowed as together
      from public.customer_order_revisions r
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', null) whole
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
      join public.order_goods_left(o.id) g on g.line_id = x.e ->> 'line_id'
      left join public.goods_delivered(o.workspace_id, 'order', o.id) d on d.line_id::text = g.line_id
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', x.e -> 'policies') p
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and o.order_type <> 'return' and o.status in ('confirmed', 'invoiced')
       and public.feature_effective(o.workspace_id, 'goodsDelivery') is true
  )
  select case when count(*) > 0 then jsonb_build_object(
           'state', case when bool_and(l.still = 0) then 'complete'
                         when bool_and(l.delivered = 0) then 'none' else 'partial' end,
           'lines', jsonb_agg(jsonb_build_object(
             'line_id', l.line_id, 'ordered', trim_scale(l.ordered)::text, 'delivered', trim_scale(l.delivered)::text,
             'left', trim_scale(l.still)::text, 'allowed', l.allowed, 'source', l.source, 'together', l.together)
             order by l.pos)) end
    from lines l;
$fn$;
revoke execute on function public.customer_order_delivery(public.customer_orders) from public, anon, authenticated;

-- Every line of the business's confirmed and invoiced orders with something left to deliver, the earliest day wanted
-- first: the order, the line and its figures as customer_order_delivery tells them. Read by whoever reads the orders
-- (DKN01), while the business delivers goods (DKJ01).
create or replace function public.order_backlog_v1(p_workspace_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  return coalesce((
    select jsonb_agg(d.line || jsonb_build_object(
             'order_id', o.id, 'reference', o.reference, 'status', o.status, 'subject_id', o.subject_member_id,
             'line_number', public.document_line_numbers(r.lines) -> (x.e ->> 'line_id'),
             'description', x.e ->> 'description', 'unit', x.e -> 'unit', 'item_id', x.e ->> 'item_id',
             'requested_on', day.wanted)
           order by day.wanted nulls last, o.created_datetime, o.id, x.pos)
      from public.customer_orders o
      join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
     cross join lateral jsonb_array_elements(public.customer_order_delivery(o) -> 'lines') d (line)
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
     cross join lateral (select coalesce(r.requested_on, public.document_day(x.e ->> 'requested_on')) as wanted) day
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       and x.e ->> 'line_id' = d.line ->> 'line_id' and (d.line ->> 'left')::numeric > 0), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.order_backlog_v1(uuid) from public, anon;
grant execute on function public.order_backlog_v1(uuid) to authenticated;

-- Refuses a delivery of order [p_order_id] that takes a part of a stopped line (DKJ05) or, of a stopped order, leaves
-- behind a line that must go with the others (DKJ06). [p_lines] as deliver_goods_v1 takes them; a line it cannot deliver
-- at all, or too much of one, is left to that function's own refusals. Called while the order is locked.
create or replace function public.order_delivery_policy_check(p_order_id uuid, p_lines jsonb)
returns void
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_due jsonb;
  v_part text;
  v_missing text;
begin
  select public.customer_order_delivery(o) -> 'lines' into v_due from public.customer_orders o where o.id = p_order_id;
  with due as (
    select d.line_id, d."left", d.allowed, d.together, w.quantity
      from jsonb_to_recordset(coalesce(v_due, '[]'::jsonb))
             as d (line_id text, "left" numeric, allowed boolean, together boolean)
      left join (select nullif(e ->> 'line_id', '')::uuid::text as line_id, nullif(e ->> 'quantity', '')::numeric as quantity
                   from jsonb_array_elements(p_lines) e) w on w.line_id = d.line_id
     where d."left" > 0
  )
  select min(due.line_id || ':' || trim_scale(due."left")::text)
           filter (where not due.allowed and due.quantity > 0 and due.quantity < due."left"),
         string_agg(due.line_id || ':' || trim_scale(due."left")::text, ',' order by due.line_id)
           filter (where due.together and due.quantity is null)
    into v_part, v_missing
    from due;
  if v_part is not null then
    raise exception 'a line without partial delivery leaves whole' using errcode = 'DKJ05', detail = v_part;
  end if;
  if v_missing is not null then
    raise exception 'an order without partial delivery leaves in one delivery' using errcode = 'DKJ06', detail = v_missing;
  end if;
end;
$fn$;
revoke execute on function public.order_delivery_policy_check(uuid, jsonb) from public, anon, authenticated;

-- ── the functions that learn of it ──────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- deliver_goods_v1: an order's delivery is held to the policies, once the order and its items are locked
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid)'::regprocedure),
    $o$  insert into public.goods_deliveries (id, workspace_id, source_kind,$o$,
    $n$  -- a stopped line leaves whole, and a stopped order in one delivery
  if p_source_kind = 'order' then
    perform public.order_delivery_policy_check(p_source_id, p_lines);
  end if;
  insert into public.goods_deliveries (id, workspace_id, source_kind,$n$);
  if v_def is null then
    raise exception '1276: deliver_goods_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_order_json: the order says what it delivered and what is left
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$    'goods_to_deliver', o.order_type$o$,
    $n$    -- what is delivered and left, per line, and whether a part of it may leave
    'delivery', public.customer_order_delivery(o),
    'goods_to_deliver', o.order_type$n$);
  if v_def is null then
    raise exception '1276: customer_order_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_order_header_clean: the header key policies; sent with nothing in it, it is removed as a key sent as null is
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_header_clean(uuid, jsonb)'::regprocedure),
    $o$  -- A key sent as JSON null is let through$o$,
    $n$  -- whether parts of the order may be delivered, and charges asked for: each on, off or left to the customer
  if not public.sales_policies_valid(p_header -> 'policies') then
    raise exception 'the policies of an order are the known ones, each on or off' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- A key sent as JSON null is let through$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$- 'payment_method' - 'contact' - 'discount_percent') loop$o$,
    $n$- 'payment_method' - 'contact' - 'discount_percent' - 'policies') loop$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$trim_scale((p_header ->> 'discount_percent')::numeric)::text) end;$o$,
    $n$trim_scale((p_header ->> 'discount_percent')::numeric)::text) end
         || case when p_header ? 'policies'
                 then jsonb_build_object('policies', public.sales_policies_clean(p_header -> 'policies'))
                 else '{}'::jsonb end;$n$);
  if v_def is null then
    raise exception '1276: a customer_order_header_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_quote_line_clean: the line key policies, of a quote and of an order
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure),
    $o$  if cardinality(v_missing) > 0 then$o$,
    $n$  if not public.sales_policies_valid(p_line -> 'policies') then v_missing := v_missing || (v_pre || 'policies'); end if;
  if cardinality(v_missing) > 0 then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'price_source', nullif(p_line ->> 'price_source', ''))));$o$,
    $n$    'price_source', nullif(p_line ->> 'price_source', ''),
    'policies', public.sales_policies_clean(p_line -> 'policies'))));$n$);
  if v_def is null then
    raise exception '1276: a customer_quote_line_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- document_lines_dated: what a line keeps from its stored self, its policies as its day
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.document_lines_dated(jsonb, jsonb, jsonb, date, date)'::regprocedure),
    $o$    v_out := v_out || jsonb_build_array(case when v_day is null$o$,
    $n$    -- the same for its policies: an app that does not know the key takes no stop away
    if (jsonb_typeof(v_sent) = 'object' and v_sent ? 'policies') is not true then
      v_line := v_line || coalesce((
        select jsonb_build_object('policies', s -> 'policies')
          from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
         where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id' and s ? 'policies'
         limit 1), '{}'::jsonb);
    end if;
    v_out := v_out || jsonb_build_array(case when v_day is null$n$);
  if v_def is null then
    raise exception '1276: document_lines_dated anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1276);
