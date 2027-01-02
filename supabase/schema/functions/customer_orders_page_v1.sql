-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_orders_page_v1(p_workspace_id uuid, p_query jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
