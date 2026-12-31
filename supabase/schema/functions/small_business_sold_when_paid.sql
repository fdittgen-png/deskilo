-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_sold_when_paid(p_workspace_id uuid, p_year integer)
 RETURNS TABLE(sold_at timestamp with time zone, day date, kind text, number text, currency text, counted boolean, goods bigint, services bigint, unsaid bigint, unread bigint, foreign_minor bigint, state text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until
      from public.workspaces w where w.id = p_workspace_id
  ), money as materialized (
    select m.* from public.invoice_money_in(p_workspace_id) m
  ), reached as (
    select m.invoice_id, bool_or(m.paid_at is null or (m.paid_at >= ws.since and m.paid_at < ws.until)) as touched,
           sum(m.cents) filter (where m.paid_at < ws.since) as before, sum(m.cents) filter (where m.paid_at is null or m.paid_at < ws.until) as by_end
      from money m cross join ws group by 1
  ), docs as materialized (
    select i.id, i.issued_at, i.number, upper(coalesce(i.currency, ws.currency)) as currency, sign(s.gross)::int as sign, abs(s.gross) as size, s.net, s.goods, s.unsaid,
           least(coalesce(r.by_end, 0), abs(s.gross)) as got
      from ws
      join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
      left join reached r on r.invoice_id = i.id
      cross join lateral public.small_business_split(i.lines, i.vat_totals, i.total_cents) s
     where r.touched or (i.issued_at < ws.until and (i.issued_at >= ws.since or coalesce(r.before, 0) < abs(i.total_cents)))
  ), given_up as (
    select m.invoice_id from public.invoice_matches m where m.workspace_id = p_workspace_id and m.writeoff_at is not null
    union
    select nullif(e ->> 'invoice_id', '')::uuid from public.invoices s join public.invoice_matches m on m.invoice_id = s.id and m.writeoff_at is not null
      cross join lateral jsonb_array_elements(case when jsonb_typeof(s.settles) = 'array' then s.settles else '[]'::jsonb end) e
     where s.workspace_id = p_workspace_id and s.kind = 'settlement' and s.voided_at is null
  ), parts as (
    -- never more than the invoice; money without a day comes last
    select m.invoice_id, m.paid_at as at, m.by_at, least(sum(m.cents) over w - m.cents, d.size) as since_cents, least(sum(m.cents) over w, d.size) as to_cents, d.size
      from money m join docs d on d.id = m.invoice_id and d.size > 0
    window w as (partition by m.invoice_id order by m.paid_at nulls last, m.n rows between unbounded preceding and current row)
    union all
    -- nothing to pay: settled by itself on the day it was issued
    select d.id, d.issued_at, d.issued_at, 0, 1, 1 from docs d where d.size = 0
  ), rows_of as (
    select p.invoice_id, p.at, p.since_cents, p.to_cents, p.size, 'sold' as state from parts p cross join ws where p.at >= ws.since and p.at < ws.until and p.to_cents > p.since_cents
    union all
    select p.invoice_id, d.issued_at, p.since_cents, p.to_cents, p.size, 'undated' from parts p join docs d on d.id = p.invoice_id cross join ws
     where p.at is null and p.to_cents > p.since_cents and p.by_at >= ws.since and d.issued_at < ws.until
    union all
    select d.id, d.issued_at, d.got, d.size, d.size, 'unpaid' from docs d cross join ws
     where d.issued_at < ws.until and d.size > d.got and not exists (select 1 from given_up g where g.invoice_id = d.id)
  )
  -- the part of each amount is what is reached with this money less what was reached before it, so the last part takes the rest
  select x.at, (x.at at time zone ws.tz)::date, 'invoice', d.number, d.currency, c.own and x.state = 'sold',
         a.goods, a.net - a.goods, a.unsaid, case when x.state = 'undated' and c.own then d.sign * (x.to_cents - x.since_cents) else 0 end::bigint,
         case when c.own then 0 else d.sign * (x.to_cents - x.since_cents) end::bigint, case when c.own then x.state else 'sold' end
    from rows_of x join docs d on d.id = x.invoice_id cross join ws
    cross join lateral (select d.currency = ws.currency as own) c
    cross join lateral (select (round(d.net::numeric * x.to_cents / x.size) - round(d.net::numeric * x.since_cents / x.size))::bigint as net,
                               (round(d.goods::numeric * x.to_cents / x.size) - round(d.goods::numeric * x.since_cents / x.size))::bigint as goods,
                               (round(d.unsaid::numeric * x.to_cents / x.size) - round(d.unsaid::numeric * x.since_cents / x.size))::bigint as unsaid) a
   -- what stands open in another currency is named once, in the year it was issued
   where c.own or x.state = 'sold' or d.issued_at >= ws.since
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind, t.number, t.currency, t.currency = ws.currency, t.goods, t.services, 0::bigint, t.unsaid, t.total_minor, 'sold'
    from ws cross join lateral public.till_sold(ws.id, ws.since, ws.until) t;
$function$
