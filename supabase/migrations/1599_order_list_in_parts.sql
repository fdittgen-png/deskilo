-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions only; an app of the last release goes on asking customer_orders_v1 and customer_quotes_v1, which are unchanged)
--
-- The lists of the sales orders and of the quotes are read a page at a time. Until now a list asked for every document whole, with its
-- revisions, its prices and its deliveries: a minute for 2 000 orders, while a row shows a number, a customer, a state and a total. A page
-- holds what its rows show. Filters, sorting, the counts of the chips and the totals are worked out over every document of the business.

-- ── what both lists share ────────────────────────────────────────────────
create function public.sales_list_query_check(p_query jsonb, p_words jsonb)
returns void
language plpgsql
immutable
set search_path to 'public'
as $function$
declare
  v_key text;
  v_value jsonb;
  v_ok boolean;
begin
  if jsonb_typeof(p_query) is distinct from 'object' then
    raise exception 'a list is asked by an object of filters' using errcode = 'DKQ06', detail = 'query';
  end if;
  for v_key, v_value in select e.key, e.value from jsonb_each(p_query) e loop
    if p_words -> v_key = '"id"'::jsonb then
      v_ok := jsonb_typeof(v_value) = 'string' and (v_value #>> '{}') ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$';
    elsif p_words ? v_key then
      v_ok := jsonb_typeof(v_value) = 'string' and (p_words -> v_key) @> jsonb_build_array(v_value);
    elsif v_key = 'customer_ids' then
      v_ok := jsonb_typeof(v_value) = 'array' and not exists (
        select 1 from jsonb_array_elements(v_value) x
         where jsonb_typeof(x) <> 'string' or (x #>> '{}') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');
    elsif v_key = 'text' then
      v_ok := jsonb_typeof(v_value) = 'string';
    elsif v_key = 'descending' then
      v_ok := jsonb_typeof(v_value) = 'boolean';
    else
      v_ok := false;
    end if;
    -- a key given as null asks for nothing, as one left out; a key nobody knows is refused even then
    if v_value = 'null'::jsonb and (p_words ? v_key or v_key in ('customer_ids', 'text', 'descending')) then
      v_ok := true;
    end if;
    if not v_ok then
      raise exception 'this list has no such filter or order' using errcode = 'DKQ06', detail = v_key;
    end if;
  end loop;
end;
$function$;
revoke execute on function public.sales_list_query_check(jsonb, jsonb) from public, anon, authenticated;
comment on function public.sales_list_query_check(jsonb, jsonb) is
  'Refuses (DKQ06, the key in the detail) what a page of orders or quotes cannot be asked by: a key it does not know, or a word that p_words does not name for its key. A key that p_words calls "id" takes the id of one record.';

create function public.sales_list_cursor(p_after jsonb, p_sort text, p_descending boolean, p_by_text boolean,
  out after_number numeric, out after_text text, out after_blank boolean, out after_created timestamptz, out after_id uuid)
language plpgsql
immutable
set search_path to 'public'
as $function$
declare
  v_value jsonb := p_after -> 'value';
begin
  -- a page goes on only in the order it was begun in
  if p_after -> 'version' is distinct from '1'::jsonb or p_after ->> 'sort' is distinct from p_sort
     or p_after -> 'descending' is distinct from to_jsonb(p_descending) then
    raise exception 'the page to continue from is not one this list gave' using errcode = 'DKQ06', detail = 'after';
  end if;
  begin
    after_created := (p_after ->> 'created')::timestamptz;
    after_id := (p_after ->> 'id')::uuid;
    after_blank := v_value = 'null'::jsonb;
    if jsonb_typeof(v_value) = 'number' and not p_by_text then after_number := (v_value #>> '{}')::numeric; end if;
    if jsonb_typeof(v_value) = 'string' and p_by_text then after_text := v_value #>> '{}'; end if;
  exception when data_exception then
    after_id := null;
  end;
  if after_id is null or after_created is null or after_blank is null or (not after_blank and after_number is null and after_text is null) then
    raise exception 'the page to continue from is not one this list gave' using errcode = 'DKQ06', detail = 'after';
  end if;
end;
$function$;
revoke execute on function public.sales_list_cursor(jsonb, text, boolean, boolean) from public, anon, authenticated;
comment on function public.sales_list_cursor(jsonb, text, boolean, boolean) is
  'The row a page of orders or quotes goes on after, out of the cursor the page before gave: the value it is sorted by, when it was made, and its id. A cursor of another order, or none of these lists, is refused (DKQ06 after).';

-- ── the goods of many orders ─────────────────────────────────────────────
-- What order_goods_left(), customer_order_delivery() and customer_order_late() say of one order, for many in one pass.
create function public.customer_orders_goods(p_workspace_id uuid, p_order_ids uuid[])
returns table (order_id uuid, goods_left boolean, late boolean, state text, delivered numeric, ordered numeric, still numeric, counts_lines boolean)
language sql
stable security definer
set search_path to 'public'
as $function$
  with known as materialized (
    -- worked out once, not for each order
    select public.workspace_today(p_workspace_id) as today, public.feature_effective(p_workspace_id, 'goodsDelivery') is true as delivers
  ), asked as materialized (
    select o.id, o.origin_quote_id, i.invoice_id
      from public.customer_orders o
      left join public.customer_order_invoicings i on i.order_id = o.id and i.workspace_id = o.workspace_id
     where o.workspace_id = p_workspace_id and o.id = any (p_order_ids) and o.order_type <> 'return' and o.status in ('confirmed', 'invoiced')
  ), line as materialized (
    select a.id as order_id, a.invoice_id, e ->> 'line_id' as line_id, (e ->> 'quantity')::numeric as ordered,
           concat_ws(chr(31), coalesce(e #>> '{unit,code}', ''), coalesce(e #>> '{unit,label}', '')) as unit,
           r.requested_on, e ->> 'requested_on' as own_day
      from asked a
      join public.customer_order_revisions r on r.order_id = a.id and r.status = 'confirmed' and r.superseded_at is null
     cross join lateral jsonb_array_elements(r.lines) e
     where e ->> 'supply' = 'goods'
  ), chain as (
    -- a delivery is made from the order, the quote it came from or the invoice it became
    select a.id as order_id, 'order' as kind, a.id from asked a
    union all select a.id, 'quote', a.origin_quote_id from asked a where a.origin_quote_id is not null
    union all select a.id, 'invoice', a.invoice_id from asked a where a.invoice_id is not null
  ), sent as materialized (
    select c.order_id, gl.line_id::text as line_id,
           -- only a line of which something came back can have pieces that go again
           sum(gl.quantity - case when exists (
             select 1 from public.goods_delivery_movements gm
               join public.stock_reversals r on r.workspace_id = gm.workspace_id and r.source_movement_id = gm.movement_id
              where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id)
           then public.goods_delivery_line_again(gl) else 0 end) as delivered
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
     group by c.order_id, gl.line_id
  ), credited as materialized (
    -- asked one by one, and only of the orders whose invoice has a credit note that stands
    select a.id as order_id, c.line_id, c.quantity
      from asked a cross join lateral public.goods_credited_ahead(p_workspace_id, 'order', a.id) c
     where exists (select 1 from public.invoices n
                    where n.workspace_id = p_workspace_id and n.credit_of_invoice_id = a.invoice_id and n.voided_at is null)
  ), sold as materialized (
    -- goods that left with the invoice, by no delivery
    select distinct x.invoice_id, x.invoice_line_id::text as line_id
      from asked a
      join public.stock_movements x on x.workspace_id = p_workspace_id and x.invoice_id = a.invoice_id
     where x.reason = 'sale' and x.invoice_line_id is not null
       and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)
  ), worked as (
    select l.order_id, l.ordered, l.unit, coalesce(s.delivered, 0) as delivered, coalesce(c.quantity, 0) as credited,
           case when (l.invoice_id, l.line_id) in (select w.invoice_id, w.line_id from sold w) then 0 else greatest(l.ordered - coalesce(s.delivered, 0) - coalesce(c.quantity, 0), 0) end as still,
           coalesce(whole.ship_confirmed_on, own.ship_confirmed_on, l.requested_on, public.document_day(l.own_day)) as due
      from line l
      left join sent s on s.order_id = l.order_id and s.line_id = l.line_id
      left join credited c on c.order_id = l.order_id and c.line_id = l.line_id
      left join public.customer_order_ship_dates whole on whole.order_id = l.order_id and whole.line_id = ''
      left join public.customer_order_ship_dates own on own.order_id = l.order_id and own.line_id = l.line_id
  ), counted as (
    select w.order_id, bool_or(w.still > 0) as goods_left,
           coalesce(bool_or(w.ordered > w.delivered + w.credited and w.due < (select k.today from known k)), false) as late,
           case when bool_and(w.still = 0) then 'complete'
                when bool_and(greatest(w.delivered, w.ordered - w.still - w.credited) = 0) then 'none' else 'partial' end as state,
           -- goods that left with the invoice are no delivery, so what is not left counts as delivered too
           sum(greatest(w.delivered, w.ordered - w.still - w.credited)) as delivered, sum(w.ordered) as ordered, sum(w.still) as still,
           -- goods in different units are never added up: their lines are counted
           count(distinct w.unit) > 1 as counts_lines,
           count(*) as lines, count(*) filter (where w.still = 0) as lines_done
      from worked w
     group by w.order_id
  )
  -- nothing is said of deliveries where goods leave on none
  select c.order_id, c.goods_left, c.late, case when f.delivers then c.state end,
         case when f.delivers then case when c.counts_lines then c.lines_done else c.delivered end end,
         case when f.delivers then case when c.counts_lines then c.lines else c.ordered end end,
         case when f.delivers then case when c.counts_lines then c.lines - c.lines_done else c.still end end,
         case when f.delivers then c.counts_lines end
    from counted c cross join known f
$function$;
revoke execute on function public.customer_orders_goods(uuid, uuid[]) from public, anon, authenticated;
comment on function public.customer_orders_goods(uuid, uuid[]) is
  'The goods of many orders of a business in one pass, for its list: whether some are left to deliver, whether that is late, and what was delivered, ordered and is left, in pieces of one unit or in lines. An order without goods, a return, and one that is not confirmed have no row.';

-- ── the payment of many orders ───────────────────────────────────────────
create function public.customer_orders_payment_states(p_workspace_id uuid, p_order_ids uuid[])
returns table (order_id uuid, state text)
language sql
stable security definer
set search_path to 'public'
as $function$
  with asked as materialized (
    select i.order_id, v.id as invoice_id, v.total_cents, m.paid_cents,
           -- an invoice that stands alone, with no credit note and nothing that waits, was returned or was given up: its one match says all
           v.voided_at is null and v.settled_by_invoice_id is null and v.total_cents >= 0 and v.kind is distinct from 'settlement'
             and (m.id is null or (m.status = 'confirmed' and m.writeoff_at is null and m.credit_ledger_id is null))
             and not exists (select 1 from public.invoices n where n.workspace_id = v.workspace_id and n.credit_of_invoice_id = v.id)
             and not exists (select 1 from public.invoice_match_payments p
                              where p.invoice_id = v.id and (p.credit_ledger_id is not null or p.event_id is not null)) as plain
      from public.customer_order_invoicings i
      join public.invoices v on v.id = i.invoice_id
      left join public.invoice_matches m on m.invoice_id = v.id
     where i.workspace_id = p_workspace_id and i.order_id = any (p_order_ids)
  )
  select a.order_id, case when a.total_cents <= coalesce(a.paid_cents, 0) then 'paid' when a.paid_cents > 0 then 'partly' else 'unpaid' end
    from asked a where a.plain
  union all
  -- every other one is asked of the one rule
  select a.order_id, s.state from asked a cross join lateral public.invoice_standing(a.invoice_id) s where not a.plain
$function$;
revoke execute on function public.customer_orders_payment_states(uuid, uuid[]) from public, anon, authenticated;
comment on function public.customer_orders_payment_states(uuid, uuid[]) is
  'The payment state of many invoiced orders in one pass, as invoice_standing() says it of each, to sort their list by. An order without an invoice has no row.';

-- ── the list of the orders ───────────────────────────────────────────────
create function public.customer_orders_page_v1(p_workspace_id uuid, p_query jsonb default '{}'::jsonb, p_limit integer default 50, p_after jsonb default null)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_query jsonb := coalesce(p_query, '{}'::jsonb);
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_status text;
  v_type text;
  v_standing text;
  v_project uuid;
  v_sort text;
  v_text text;
  v_words text[];
  v_buyers uuid[];
  v_descending boolean;
  v_by_text boolean;
  v_after record;
  v_answer jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  perform public.sales_list_query_check(v_query, '{
    "status": ["draft", "confirmed", "invoiced", "cancelled"],
    "type": ["sales", "return", "project", "retail"],
    "standing": ["to-deliver", "part-delivered", "late"],
    "project_id": "id",
    "sort": ["number", "type", "customer", "state", "delivery", "payment", "wanted-by", "ships-on", "total"]}');
  v_status := v_query ->> 'status';
  v_type := v_query ->> 'type';
  v_standing := v_query ->> 'standing';
  v_project := (v_query ->> 'project_id')::uuid;
  v_sort := v_query ->> 'sort';
  v_text := public.fold_for_search(nullif(btrim(v_query ->> 'text'), ''));
  v_words := regexp_split_to_array(v_text, '\s+');
  if jsonb_typeof(v_query -> 'customer_ids') = 'array' then
    v_buyers := array(select x::uuid from jsonb_array_elements_text(v_query -> 'customer_ids') x);
  end if;
  -- newest first, until a column says otherwise
  v_descending := coalesce((v_query ->> 'descending')::boolean, v_sort is null);
  v_by_text := coalesce(v_sort in ('number', 'customer'), false);
  select null::numeric as after_number, null::text as after_text, null::boolean as after_blank, null::timestamptz as after_created, null::uuid as after_id into v_after;
  if p_after is not null then
    select * into v_after from public.sales_list_cursor(p_after, v_sort, v_descending, v_by_text);
  end if;

  with business as materialized (
    select o.id, o.subject_member_id as buyer, o.reference, o.status, o.order_type, o.created_datetime as created -- real time: newest first is the order the documents were entered in
      from public.customer_orders o
     where o.workspace_id = p_workspace_id and (v_type is null or o.order_type = v_type) and (v_buyers is null or o.subject_member_id = any (v_buyers))
       and (v_project is null or o.project_id = v_project)
  ), named as materialized (
    -- the names of all are read only where they are searched or sorted by
    select b.buyer, public.billing_customer_name(b.buyer) as name
      from (select distinct x.buyer from business x) b where v_text is not null or v_sort = 'customer'
  ), kept as materialized (
    select b.*, n.name from business b left join named n on n.buyer = b.buyer
     cross join lateral (select case when v_text is not null then public.fold_for_search(concat(b.reference, ' ', n.name)) end as said) t
     -- each typed word is in the number or in the name, in whatever order
     where v_text is null or not exists (select 1 from unnest(v_words) w where position(w in t.said) = 0)
  ), goods as materialized (
    select g.* from public.customer_orders_goods(p_workspace_id, array(select k.id from kept k where k.status in ('confirmed', 'invoiced'))) g
  ), matched as materialized (
    select k.*, g.goods_left, g.late, g.state as delivery, g.delivered, g.ordered, g.still, g.counts_lines
      from kept k left join goods g on g.order_id = k.id
     where (v_status is null or k.status = v_status)
       and (v_standing is null or (v_standing = 'to-deliver' and g.goods_left) or (v_standing = 'part-delivered' and g.state = 'partial')
            or (v_standing = 'late' and g.late))
  ), paid as materialized (
    select p.* from public.customer_orders_payment_states(p_workspace_id, array(select m.id from matched m)) p where v_sort = 'payment'
  ), said as materialized (
    -- a row says the working draft, else the revision in force, and the amounts of the revision in force: a draft has none
    select m.*, coalesce(d.id, c.id, l.id) as revision_id, case when d.id is not null then d.requested_on when c.id is not null then c.requested_on else l.requested_on end as wanted,
           case when c.id is not null then d.revision end as amendment, d.id is not null as drafted,
           (select s.ship_confirmed_on from public.customer_order_ship_dates s where s.order_id = m.id and s.line_id = '') as ships,
           case when jsonb_typeof(t.totals -> 'total_cents') = 'number' then (t.totals ->> 'total_cents')::numeric end as cents,
           t.totals ->> 'currency' as currency
      from matched m
      left join lateral (select r.id, r.revision, r.requested_on from public.customer_order_revisions r
                          where r.order_id = m.id and r.status <> 'confirmed' order by r.revision desc limit 1) d on true
      left join lateral (select r.id, r.requested_on, r.frozen -> 'totals' as totals from public.customer_order_revisions r
                          where r.order_id = m.id and r.status = 'confirmed' and r.superseded_at is null order by r.revision desc limit 1) c on true
      left join lateral (select r.id, r.requested_on, r.frozen -> 'totals' as totals from public.customer_order_revisions r
                          where r.order_id = m.id and d.id is null and c.id is null order by r.revision desc limit 1) l on true
     cross join lateral (select coalesce(c.totals, l.totals) as totals) t
  ), keyed as (
    select s.*,
           case when v_sort is null then extract(epoch from s.created)
                when v_sort = 'type' then array_position(array['sales', 'return', 'project', 'retail'], s.order_type)
                when v_sort = 'state' then array_position(array['draft', 'confirmed', 'invoiced', 'cancelled'], s.status)
                when v_sort = 'delivery' then array_position(array['none', 'partial', 'complete'], s.delivery)
                when v_sort = 'payment' then array_position(array['none', 'unpaid', 'partly', 'paid', 'void', 'credited', 'given_up'], coalesce(p.state, 'none'))
                when v_sort = 'wanted-by' then s.wanted - date '2000-01-01'
                when v_sort = 'ships-on' then s.ships - date '2000-01-01'
                when v_sort = 'total' then s.cents end as key_number,
           case when v_sort = 'number' then public.document_number_key(nullif(s.reference, ''))
                when v_sort = 'customer' then public.fold_for_search(nullif(s.name, '')) end collate "C" as key_text
      from said s left join paid p on p.order_id = s.id
  ), ranked as (
    -- a row without the value comes last whichever way the list is sorted; equal values stand newest first
    select k.*, row_number() over (order by k.blank, k.signed, case when not v_descending then k.key_text end, case when v_descending then k.key_text end desc,
                                            k.created desc, k.id) as place
      from (select x.*, nullif(x.key_text, '') is null and x.key_number is null as blank, case when v_descending then -x.key_number else x.key_number end as signed from keyed x) k
     where v_after.after_id is null
        or k.blank > v_after.after_blank
        or (k.blank = v_after.after_blank and (
              coalesce(k.signed, 0) > case when v_descending then -coalesce(v_after.after_number, 0) else coalesce(v_after.after_number, 0) end
           or (coalesce(k.key_number, 0) = coalesce(v_after.after_number, 0) and (
                 (coalesce(k.key_text, '') <> coalesce(v_after.after_text, '')
                  and (coalesce(k.key_text, '') > coalesce(v_after.after_text, '') collate "C") <> v_descending)
              or (coalesce(k.key_text, '') = coalesce(v_after.after_text, '')
                  and (k.created < v_after.after_created or (k.created = v_after.after_created and k.id > v_after.after_id)))))))
  ), page as materialized (
    select r.* from ranked r where r.place <= v_limit + 1
  )
  select jsonb_build_object(
    'orders', coalesce((
      select jsonb_agg(jsonb_build_object(
               'order_id', p.id, 'subject_id', p.buyer, 'customer_name', coalesce(p.name, public.billing_customer_name(p.buyer)),
               'reference', p.reference, 'status', p.status, 'order_type', p.order_type,
               -- the revision being written while another is in force
               'amendment', p.amendment,
               'closed', case when o.closed_at is not null then jsonb_build_object(
                 'ordered', trim_scale(o.closed_ordered)::text, 'delivered', trim_scale(o.closed_delivered)::text) end,
               'requested_on', p.wanted, 'ship_confirmed_on', p.ships,
               'currency', public.customer_order_revision_currency(r),
               'totals', case when p.cents is not null then jsonb_build_object('total_cents', p.cents, 'currency', p.currency) end,
               -- a draft that misses something has no total yet
               'incomplete', p.drafted and cardinality(public.document_lines_missing(r.workspace_id, r.lines)) > 0,
               'late', coalesce(p.late, false), 'goods_to_deliver', coalesce(p.goods_left, false),
               'delivery', case when p.delivery is not null then jsonb_build_object('state', p.delivery, 'delivered', trim_scale(p.delivered)::text,
                 'ordered', trim_scale(p.ordered)::text, 'left', trim_scale(p.still)::text, 'counts_lines', p.counts_lines) end,
               'invoicing', case when i.invoice_id is not null then jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number) end,
               'payment', jsonb_build_object('state', coalesce(s.state, 'none'), 'invoice_id', i.invoice_id, 'paid_minor', coalesce(s.paid, 0),
                 'open_minor', coalesce(s.open, 0), 'given_up_minor', coalesce(s.given_up, 0))
                 || case when s.collector_id is not null then jsonb_build_object('collective', public.invoice_collective_json(i.invoice_id)) else '{}'::jsonb end)
               order by p.place)
        from page p
        join public.customer_orders o on o.id = p.id
        left join public.customer_order_revisions r on r.id = p.revision_id
        left join public.customer_order_invoicings i on i.order_id = p.id
        left join public.invoices v on v.id = i.invoice_id
        left join lateral public.invoice_standing(i.invoice_id) s on true
       where p.place <= v_limit), '[]'::jsonb),
    'counts', (
      select jsonb_build_object(
               'draft', count(*) filter (where k.status = 'draft'), 'confirmed', count(*) filter (where k.status = 'confirmed'),
               'invoiced', count(*) filter (where k.status = 'invoiced'), 'cancelled', count(*) filter (where k.status = 'cancelled'),
               'to-deliver', count(*) filter (where g.goods_left), 'part-delivered', count(*) filter (where g.state = 'partial'),
               'late', count(*) filter (where g.late))
        from kept k left join goods g on g.order_id = k.id),
    'matched', (select count(*) from said),
    'totals', coalesce((
      select jsonb_agg(jsonb_build_object('currency', t.currency, 'total_cents', t.cents) order by t.currency)
        from (select s.currency, sum(s.cents) as cents from said s where s.cents is not null group by s.currency) t), '[]'::jsonb),
    -- an amount that is not known is in no sum, and is counted here
    'without_total', (select count(*) from said s where s.cents is null),
    'next', (
      select jsonb_build_object('version', 1, 'sort', v_sort, 'descending', v_descending,
                                'value', case when v_by_text then to_jsonb(nullif(p.key_text, '')) else to_jsonb(p.key_number) end,
                                'created', p.created, 'id', p.id)
        from page p where p.place = v_limit and exists (select 1 from page x where x.place > v_limit)))
    into v_answer;
  return v_answer;
end;
$function$;
revoke execute on function public.customer_orders_page_v1(uuid, jsonb, integer, jsonb) from public, anon;
grant execute on function public.customer_orders_page_v1(uuid, jsonb, integer, jsonb) to authenticated;
comment on function public.customer_orders_page_v1(uuid, jsonb, integer, jsonb) is
  'One page of the sales orders of a business, for its list: what a row and a card show, how many orders each chip holds, how many the query finds and what they come to by currency. Filters, sorting, counts and totals are worked out over every order. p_after is the next of the page before.';

-- ── the list of the quotes ───────────────────────────────────────────────
create function public.customer_quotes_page_v1(p_workspace_id uuid, p_query jsonb default '{}'::jsonb, p_limit integer default 50, p_after jsonb default null)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_query jsonb := coalesce(p_query, '{}'::jsonb);
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_status text;
  v_sort text;
  v_text text;
  v_words text[];
  v_buyers uuid[];
  v_descending boolean;
  v_by_text boolean;
  v_today date;
  v_currency text;
  v_after record;
  v_answer jsonb;
begin
  if not public.customer_quotes_readable(p_workspace_id) then
    raise exception 'reading quotes needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  perform public.sales_list_query_check(v_query, '{
    "status": ["draft", "sent", "accepted"],
    "sort": ["number", "customer", "state", "valid-until", "total"]}');
  v_status := v_query ->> 'status';
  v_sort := v_query ->> 'sort';
  v_text := public.fold_for_search(nullif(btrim(v_query ->> 'text'), ''));
  v_words := regexp_split_to_array(v_text, '\s+');
  if jsonb_typeof(v_query -> 'customer_ids') = 'array' then
    v_buyers := array(select x::uuid from jsonb_array_elements_text(v_query -> 'customer_ids') x);
  end if;
  -- newest first, until a column says otherwise
  v_descending := coalesce((v_query ->> 'descending')::boolean, v_sort is null);
  v_by_text := coalesce(v_sort in ('number', 'customer'), false);
  v_today := public.workspace_today(p_workspace_id);
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  select null::numeric as after_number, null::text as after_text, null::boolean as after_blank, null::timestamptz as after_created, null::uuid as after_id into v_after;
  if p_after is not null then
    select * into v_after from public.sales_list_cursor(p_after, v_sort, v_descending, v_by_text);
  end if;

  with business as materialized (
    select q.id, q.subject_member_id as buyer, q.reference, q.status, q.created_datetime as created, q.set_aside_at is not null as set_aside -- real time: newest first is the order the documents were entered in
      from public.customer_quotes q
     where q.workspace_id = p_workspace_id and (v_buyers is null or q.subject_member_id = any (v_buyers))
  ), named as materialized (
    -- the names of all are read only where they are searched or sorted by
    select b.buyer, public.billing_customer_name(b.buyer) as name
      from (select distinct x.buyer from business x) b where v_text is not null or v_sort = 'customer'
  ), kept as materialized (
    select b.*, n.name,
           -- an offer nobody accepted, past its validity on the day of the business: it is among the sent ones no more
           b.status = 'sent' and not exists (
             select 1 from public.customer_quote_revisions r
              where r.quote_id = b.id and r.status = 'sent' and r.superseded_at is null and r.valid_until >= v_today) as expired
      from business b left join named n on n.buyer = b.buyer
     cross join lateral (select case when v_text is not null then public.fold_for_search(concat(b.reference, ' ', n.name)) end as said) t
     -- each typed word is in the number or in the name, in whatever order
     where v_text is null or not exists (select 1 from unnest(v_words) w where position(w in t.said) = 0)
  ), matched as materialized (
    select k.* from kept k where v_status is null or (k.status = v_status and not k.expired)
  ), said as materialized (
    -- a row says the working draft, else the revision the customer has, and the amounts of that one: a draft has none
    select m.*, coalesce(d.id, c.id, l.id) as revision_id, case when d.id is not null then d.valid_until when c.id is not null then c.valid_until else l.valid_until end as valid_until,
           case when c.id is not null then d.revision end as amendment, d.id is not null as drafted,
           case when jsonb_typeof(t.totals -> 'total_cents') = 'number' then (t.totals ->> 'total_cents')::numeric end as cents,
           t.totals ->> 'currency' as currency
      from matched m
      left join lateral (select r.id, r.revision, r.valid_until from public.customer_quote_revisions r
                          where r.quote_id = m.id and r.status <> 'sent' order by r.revision desc limit 1) d on true
      left join lateral (select r.id, r.valid_until, r.frozen -> 'totals' as totals from public.customer_quote_revisions r
                          where r.quote_id = m.id and r.status = 'sent' and r.superseded_at is null order by r.revision desc limit 1) c on true
      left join lateral (select r.id, r.valid_until, r.frozen -> 'totals' as totals from public.customer_quote_revisions r
                          where r.quote_id = m.id and d.id is null and c.id is null order by r.revision desc limit 1) l on true
     cross join lateral (select coalesce(c.totals, l.totals) as totals) t
  ), keyed as (
    select s.*,
           case when v_sort is null then extract(epoch from s.created)
                when v_sort = 'state' then array_position(array['draft', 'sent', 'accepted', 'declined', 'cancelled', 'converted'], s.status)
                when v_sort = 'valid-until' then s.valid_until - date '2000-01-01'
                when v_sort = 'total' then s.cents end as key_number,
           case when v_sort = 'number' then public.document_number_key(nullif(s.reference, ''))
                when v_sort = 'customer' then public.fold_for_search(nullif(s.name, '')) end collate "C" as key_text
      from said s
  ), ranked as (
    -- a row without the value comes last whichever way the list is sorted; equal values stand newest first
    select k.*, row_number() over (order by k.blank, k.signed, case when not v_descending then k.key_text end, case when v_descending then k.key_text end desc,
                                            k.created desc, k.id) as place
      from (select x.*, nullif(x.key_text, '') is null and x.key_number is null as blank, case when v_descending then -x.key_number else x.key_number end as signed from keyed x) k
     where v_after.after_id is null
        or k.blank > v_after.after_blank
        or (k.blank = v_after.after_blank and (
              coalesce(k.signed, 0) > case when v_descending then -coalesce(v_after.after_number, 0) else coalesce(v_after.after_number, 0) end
           or (coalesce(k.key_number, 0) = coalesce(v_after.after_number, 0) and (
                 (coalesce(k.key_text, '') <> coalesce(v_after.after_text, '')
                  and (coalesce(k.key_text, '') > coalesce(v_after.after_text, '') collate "C") <> v_descending)
              or (coalesce(k.key_text, '') = coalesce(v_after.after_text, '')
                  and (k.created < v_after.after_created or (k.created = v_after.after_created and k.id > v_after.after_id)))))))
  ), page as materialized (
    select r.* from ranked r where r.place <= v_limit + 1
  )
  select jsonb_build_object(
    'quotes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'quote_id', p.id, 'subject_id', p.buyer, 'customer_name', coalesce(p.name, public.billing_customer_name(p.buyer)),
               'reference', p.reference, 'status', p.status, 'expired', p.expired, 'was_set_aside', p.set_aside,
               -- the revision being written while the customer has another
               'amendment', p.amendment,
               'valid_until', p.valid_until,
               'totals', case when p.cents is not null then jsonb_build_object('total_cents', p.cents, 'currency', p.currency) end,
               -- a draft that misses something has no amount yet
               'incomplete', f.incomplete,
               -- what the lines of a complete draft come to before VAT, in the currency of the business; null while one is not a number
               'net_so_far', case when p.cents is null and p.drafted and not f.incomplete then (
                 select case when count(*) = count(x.net) and count(*) > 0 then jsonb_build_object('net_minor', sum(x.net), 'currency', v_currency) end
                   from (select case when a.quantity ~ '^-?[0-9]+([.][0-9]+)?$' and a.price ~ '^-?[0-9]+([.][0-9]+)?$' and a.base ~ '^[0-9]+([.][0-9]+)?$'
                                     then round(a.quantity::numeric * a.price::numeric * 10 ^ public.currency_minor_digits(v_currency) / nullif(a.base::numeric, 0)) end as net
                           from jsonb_array_elements(r.lines) e
                          cross join lateral (select e ->> 'quantity' as quantity, e ->> 'unit_price' as price, coalesce(e ->> 'base_quantity', '1') as base) a) x) end)
               order by p.place)
        from page p
        left join public.customer_quote_revisions r on r.id = p.revision_id
       cross join lateral (select p.drafted and cardinality(public.document_lines_missing(r.workspace_id, r.lines)) > 0 as incomplete) f
       where p.place <= v_limit), '[]'::jsonb),
    'counts', (
      select jsonb_build_object('draft', count(*) filter (where k.status = 'draft'), 'sent', count(*) filter (where k.status = 'sent' and not k.expired),
                                'accepted', count(*) filter (where k.status = 'accepted'))
        from kept k),
    'matched', (select count(*) from said),
    'totals', coalesce((
      select jsonb_agg(jsonb_build_object('currency', t.currency, 'total_cents', t.cents) order by t.currency)
        from (select s.currency, sum(s.cents) as cents from said s where s.cents is not null group by s.currency) t), '[]'::jsonb),
    -- an amount that is not known is in no sum, and is counted here
    'without_total', (select count(*) from said s where s.cents is null),
    'next', (
      select jsonb_build_object('version', 1, 'sort', v_sort, 'descending', v_descending,
                                'value', case when v_by_text then to_jsonb(nullif(p.key_text, '')) else to_jsonb(p.key_number) end,
                                'created', p.created, 'id', p.id)
        from page p where p.place = v_limit and exists (select 1 from page x where x.place > v_limit)))
    into v_answer;
  return v_answer;
end;
$function$;
revoke execute on function public.customer_quotes_page_v1(uuid, jsonb, integer, jsonb) from public, anon;
grant execute on function public.customer_quotes_page_v1(uuid, jsonb, integer, jsonb) to authenticated;
comment on function public.customer_quotes_page_v1(uuid, jsonb, integer, jsonb) is
  'One page of the quotes of a business, for its list: what a row shows, how many quotes each chip holds, how many the query finds and what they come to by currency. Filters, sorting, counts and totals are worked out over every quote. p_after is the next of the page before.';

-- A visitor of a shown business reads the two lists as the app does. Both functions only read.
insert into public.look_readings (kind, name) values
('function', 'customer_orders_page_v1'), ('function', 'customer_quotes_page_v1');

select public.set_deskilo_schema_version(1599);
