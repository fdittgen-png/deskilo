-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quotes_page_v1(p_workspace_id uuid, p_query jsonb DEFAULT '{}'::jsonb, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
