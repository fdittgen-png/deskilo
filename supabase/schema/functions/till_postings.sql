-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_country text, p_tz text, p_currency text, p_unassigned boolean, p_unissued datemultirange)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e record;
  a record;
  v_lines jsonb;
  v_entry jsonb;
  v_grp text;
  v_entries jsonb[] := '{}';
  v_loose jsonb[] := '{}';
begin
  if not exists (select 1 from public.counter_receipts r where r.workspace_id = p_workspace_id)
     and not exists (select 1 from public.counter_day_closes c where c.workspace_id = p_workspace_id) then
    return '{"entries": [], "unissued": []}'::jsonb;
  end if;
  for e in
    with receipts as materialized (
      select r.*, r.site_id is null as loose from public.till_book_receipts(p_workspace_id, p_tz, p_from, p_to) r
       where not r.left_out and (r.site_id = p_issuer_site_id or (r.site_id is null and p_unassigned))
    ), sessions as materialized (
      select s.*, t.site_id is null as loose, c.id as close_id, c.number, c.business_date, c.created_datetime as final_at
        from public.counter_till_sessions s
        join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
        join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
       where s.workspace_id = p_workspace_id and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
    ), sales as materialized (
      -- the document of a till without sessions is the first receipt of its day
      select r.*, coalesce(r.close_id, first_value(r.id) over (partition by r.close_id, r.day, r.currency order by r.finalized_at, r.number)) as doc,
             coalesce(c.number, first_value(r.number) over (partition by r.close_id, r.day, r.currency order by r.finalized_at, r.number)) as doc_number,
             max(r.final_at) over (partition by r.close_id, r.day, r.currency) as doc_final_at
        from receipts r left join public.counter_day_closes c on c.id = r.close_id where r.kind = 'sale'
    ), moves (doc, number, final_at, loose, day, currency, n, role, qualifier, amount) as (
      -- Money of the drawer: debit above zero. The key a card payment bears is the reference of that one payment, typed
      -- in at the terminal: it names no provider, so the card receipts are one sum.
      select x.doc, x.doc_number, x.doc_final_at, x.loose, x.day, x.currency, case when t.kind = 'cash' then 1 else 2 end,
             case when t.kind = 'cash' then 'cash' else 'card_receipts' end, case when t.kind = 'other' then 'other' end, t.amount_minor
        from sales x join public.counter_tenders t on t.workspace_id = p_workspace_id and t.receipt_id = x.id and t.state = 'accepted'
      union all
      select s.close_id, s.number, s.final_at, s.loose, m.day, p_currency, m.n, v.role, v.qualifier, v.amount
        from sessions s
        cross join lateral (
          select (f.created_datetime at time zone p_tz)::date as day, 4 as n, 'customers' as role, null::text as qualifier, f.amount_minor as amount
            from public.counter_refunds f where f.workspace_id = p_workspace_id and f.till_session_id = s.id and f.kind = 'cash'
          union all
          select (k.created_datetime at time zone p_tz)::date, 5,
                 -- The drawer does not settle the bill, so its payment may be recorded as well: the creditor is not
                 -- debited here, the money waits until the two are linked.
                 case when k.kind = 'paid_out' and k.reason = 'expense' and k.purchase_document_id is null then 'expenses' else 'clearing' end,
                 case when k.purchase_document_id is not null then 'supplier_bill' when not (k.kind = 'paid_out' and k.reason = 'expense') then k.reason end,
                 case when k.kind = 'paid_out' then k.amount_minor else -k.amount_minor end
            from public.counter_cash_entries k where k.workspace_id = p_workspace_id and k.session_id = s.id
          union all
          select s.business_date, 6, 'clearing', 'refused_sale', -(o.cash_given_minor - o.change_minor)
            from public.counter_offline_sales o where o.workspace_id = p_workspace_id and o.till_session_id = s.id and o.state = 'refused'
          union all select s.business_date, 7, 'cash_difference', null, -s.difference_minor
          union all select s.business_date, 8, 'clearing', 'cash_deposit', s.banked_minor) m
        -- every such movement has its other side in the drawer
        cross join lateral (values (m.role, m.qualifier, m.amount), ('cash', null, -m.amount)) v(role, qualifier, amount)
       where m.amount <> 0
    ), sold as (
      select x.doc, x.doc_number as number, x.doc_final_at as final_at, x.loose, x.day, x.currency, (l.frozen ->> 'vat_percent')::numeric as percent,
             coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S') as category, l.net_minor as net, l.tax_minor as vat,
             coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods' as goods
        from sales x join public.counter_receipt_lines l on l.workspace_id = p_workspace_id and l.receipt_id = x.id
    ), parts (doc, number, final_at, loose, day, currency, part) as (
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency,
             jsonb_build_object('n', g.n, 'role', g.role, 'qualifier', g.qualifier, 'amount', sum(g.amount))
        from moves g group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency, g.n, g.role, g.qualifier having sum(g.amount) <> 0
      union all
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency,
             jsonb_build_object('n', 3, 'percent', g.percent, 'category', g.category, 'net', sum(g.net), 'vat', sum(g.vat),
                                'goods_net', coalesce(sum(g.net) filter (where g.goods), 0), 'goods_vat', coalesce(sum(g.vat) filter (where g.goods), 0))
        from sold g group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency, g.percent, g.category
      union all
      -- a sale whose tenders do not reach its total leaves the rest owed
      select g.doc, g.number, g.final_at, g.loose, g.day, g.currency, jsonb_build_object('n', 9, 'role', 'customers', 'amount', sum(g.amount))
        from (select s.doc, s.number, s.final_at, s.loose, s.day, s.currency, s.net + s.vat as amount from sold s
              union all select m.doc, m.number, m.final_at, m.loose, m.day, m.currency, -m.amount from moves m) g
       group by g.doc, g.number, g.final_at, g.loose, g.day, g.currency having sum(g.amount) <> 0
    ), days as (
      select p.doc, p.number, p.loose, p.day, p.currency, max(p.final_at) as final_at,
             jsonb_agg(p.part order by (p.part ->> 'n')::int, (p.part ->> 'percent')::numeric desc nulls last, p.part ->> 'category' collate "C",
                       p.part ->> 'role' collate "C" = 'cash', p.part ->> 'role' collate "C", p.part ->> 'qualifier' collate "C") as parts
        from parts p group by p.doc, p.number, p.loose, p.day, p.currency
    )
    select 'till_day' as kind, d.doc, d.number, d.loose, d.day, public.till_book_day(p_workspace_id, d.day, d.final_at, p_tz) as book_day, d.currency, d.parts,
           row_number() over (partition by d.doc order by d.day, d.currency, d.loose) as part,
           (select jsonb_build_object('first', (array_agg(x.number order by x.finalized_at, x.number collate "C"))[1],
                                      'last', (array_agg(x.number order by x.finalized_at desc, x.number collate "C" desc))[1], 'count', count(*))
              from sales x where x.doc = d.doc and x.day = d.day and x.currency = d.currency and x.loose = d.loose having count(*) > 0) as receipts
      from days d
    union all
    -- a correction lowers revenue and tax and leaves the money owed, on the day it was made
    select 'till_correction', r.id, r.number, r.loose, r.day, public.till_book_day(p_workspace_id, r.day, r.final_at, p_tz), r.currency,
           (select jsonb_agg(g.part order by g.percent desc nulls last, g.category collate "C")
              from (select (l.frozen ->> 'vat_percent')::numeric as percent, coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S') as category,
                           jsonb_build_object('percent', (l.frozen ->> 'vat_percent')::numeric, 'category', coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S'),
                             'net', -sum(l.net_minor), 'vat', -sum(l.tax_minor),
                             'goods_net', -coalesce(sum(l.net_minor) filter (where coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods'), 0),
                             'goods_vat', -coalesce(sum(l.tax_minor) filter (where coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods'), 0)) as part
                      from public.counter_receipt_lines l where l.workspace_id = p_workspace_id and l.receipt_id = r.id group by 1, 2) g)
             || jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', -r.total_minor)), 1, null
      from receipts r where r.kind = 'correction'
    union all
    -- money given back outside a session: another way than cash, or from a drawer that is not counted
    select 'till_refund', f.id, k.number, t.site_id is null, y.day, public.till_book_day(p_workspace_id, y.day, f.created_datetime, p_tz), k.currency,
           jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', f.amount_minor),
             jsonb_build_object('role', case when f.kind = 'cash' then 'cash' else 'card_receipts' end, 'amount', -f.amount_minor,
               'qualifier', case when f.kind <> 'cash' and not exists (select 1 from public.counter_tenders x
                  where x.workspace_id = p_workspace_id and x.receipt_id = o.id and x.state = 'accepted' and x.kind = 'card') then 'other' end)),
           -- all of them bear the number of their correction
           row_number() over (partition by f.receipt_id order by f.created_datetime, f.id), null
      from public.counter_refunds f
      join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
      join public.counter_receipts o on o.workspace_id = k.workspace_id and o.id = k.corrects_receipt_id
      left join public.counter_till_sessions s on s.workspace_id = o.workspace_id and s.id = o.till_session_id
      left join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
      cross join lateral (select (f.created_datetime at time zone p_tz)::date as day) y
     where f.workspace_id = p_workspace_id and (f.kind <> 'cash' or f.till_session_id is null)
       and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
    union all
    -- An invoice paid at the till and paid back there stands nowhere among the payments any more: the money came in on
    -- the one day and left on the other. A payment that stands is an entry of the invoice's receipts.
    select case when y.back then 'till_payment_reversed' else 'till_payment' end, i.id, y.number, i.site_id is null, y.day, y.day, i.currency,
           (select jsonb_agg(jsonb_build_object('role', case when x.kind = 'cash' then 'cash' else 'card_receipts' end, 'qualifier',
                               case when x.kind = 'other' then 'other' end, 'amount', case when y.back then -x.amount_minor else x.amount_minor end) order by x.part)
              from public.counter_tenders x where x.workspace_id = p_workspace_id and x.receipt_id = v.payment_receipt_id and x.state = 'accepted')
             || jsonb_build_array(jsonb_build_object('role', 'customers', 'amount', case when y.back then v.amount_minor else -v.amount_minor end)), 1, null
      from public.counter_payment_reversals v
      join public.invoices i on i.id = v.invoice_id
      join public.counter_receipts p on p.id = v.payment_receipt_id
      join public.counter_receipts b on b.id = v.reversal_receipt_id
      cross join lateral (values (false, p.number, (p.finalized_at at time zone p_tz)::date), (true, b.number, (b.finalized_at at time zone p_tz)::date)) y(back, number, day)
     where v.workspace_id = p_workspace_id and i.voided_at is null and (i.site_id = p_issuer_site_id or (i.site_id is null and p_unassigned))
       and not public.till_day_left_out(p_workspace_id, (p.finalized_at at time zone p_tz)::date)
     order by 6, 1, 3, 9
  loop
    if e.book_day not between p_from and p_to or public.till_day_left_out(p_workspace_id, e.day) then continue; end if;
    v_lines := '[]'::jsonb;
    for a in select x.p from jsonb_array_elements(e.parts) with ordinality x(p, n) order by x.n loop
      if a.p ? 'net' then
        v_grp := nullif(public.posting_rate_group(p_country, (a.p ->> 'percent')::numeric, a.p ->> 'category', e.day), '');
        v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, e.book_day, v_grp, (a.p ->> 'net')::bigint, (a.p ->> 'vat')::bigint, 'vat_output',
          jsonb_build_object('net', a.p -> 'goods_net', 'vat', a.p -> 'goods_vat'));
      else
        v_lines := v_lines || public.posting_line(p_issuer_site_id, a.p ->> 'role', a.p ->> 'qualifier', e.book_day, (a.p ->> 'amount')::bigint, true);
      end if;
    end loop;
    if v_lines = '[]'::jsonb then continue; end if;
    v_entry := public.posting_entry(case when e.kind like 'till_payment%' then 'bank' else 'other' end, e.kind, e.book_day, e.doc, e.number, e.currency, v_lines) -> 0;
    if e.part > 1 then v_entry := v_entry || jsonb_build_object('part', e.part); end if;
    if e.receipts is not null then v_entry := v_entry || jsonb_build_object('receipts', e.receipts); end if;
    -- booked later than it was sold: the entry says when that was
    if e.book_day <> e.day then v_entry := v_entry || jsonb_build_object('sold_on', e.day); end if;
    if e.loose and e.book_day <@ p_unissued then v_loose := array_append(v_loose, v_entry); else v_entries := array_append(v_entries, v_entry); end if;
  end loop;
  return jsonb_build_object('entries', to_jsonb(v_entries), 'unissued', to_jsonb(v_loose));
end;
$function$
