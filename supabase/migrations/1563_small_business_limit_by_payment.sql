-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no function for apps is new; small_business_turnover_v1 says more where money received counts; helpers; one row of reference data)
-- An app of the last release shows the turnover by payment as its turnover of the year. It has no sentence for what is not yet paid, and
-- names an invoice whose payment has no day among those in another currency.
--
-- For the limit for small businesses an invoice counts on the day the law of the country names.
--   * Which day that is stands in the reference data: a tax point of its own, keyed small_business, in the shape of the policy for the
--     return. A country without that row counts by the day of issue, and its answer stays the same to the byte.
--   * Where money received counts, the days and the shares are those of the VAT return on receipts (vat_return_parts). A pgTAP file holds
--     both against each other.
--   * Where the day counts on which the VAT falls due, it is again the day of the return: goods on their delivery, an invoice of a business
--     that chose invoices when it is issued, and everything else when the money comes in.
--   * What was invoiced and not yet paid stands beside the turnover, and money whose day nobody recorded is named, never guessed.

-- ── 1. the day that counts ───────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('tax_point', 'DE', 'small_business', '2025-01-01', '{"standard":"receipt","invoice_option":false,"cash_option":false,"cash_backstop":"none"}'::jsonb, '§ 19 (2) UStG, gesetze-im-internet.de: the turnover of a small business is what it received, for goods and services alike', true),
('tax_point', 'FR', 'small_business', '2026-07-01', '{"standard":"receipt","invoice_option":true,"cash_option":false,"cash_backstop":"none","goods":"delivery"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 180, read in a reprint: the turnover is made of the sales whose VAT has fallen due. That a service falls due with its payment, or its invoice where the seller chose that, and goods on their day is the rule of the return. Not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Which day an invoice counts on for the limit for small businesses in [p_country] on the day [p_on]: 'issued', 'paid', or 'tax_due'
-- where a business may choose invoices or goods have a day of their own. Only the country's own row speaks; without one it is the day of issue.
-- A year takes the rule of its last day (the running one of today), so where a rule changes an invoice can stand in two years, or a delivery in none.
create function public.small_business_day_rule(p_country text, p_on date)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce((select case when t.value ->> 'standard' is distinct from 'receipt' then 'issued'
                               when coalesce((t.value ->> 'invoice_option')::boolean, false) or t.value ->> 'goods' = 'delivery' then 'tax_due' else 'paid' end
                     from public.tax_reference t
                    where t.domain = 'tax_point' and t.key = 'small_business' and t.country = upper(btrim(coalesce(p_country, '')))
                      and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)), 'issued');
$fn$;
revoke execute on function public.small_business_day_rule(text, date) from public, anon, authenticated;
grant execute on function public.small_business_day_rule(text, date) to service_role;

-- ── 2. what an invoice sold ──────────────────────────────────────────────
-- What the limit takes from one invoice: its net, the goods in it, the part of the services whose lines do not say what they sold, and the
-- sum of its lines, which the money is measured against.
create function public.small_business_split(p_lines jsonb, p_vat_totals jsonb, p_total bigint)
returns table (net bigint, goods bigint, unsaid bigint, gross bigint)
language sql immutable set search_path = public as $fn$
  select n.net, g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, coalesce(l.gross, p_total)
    from (select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
                 coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid,
                 coalesce(sum(x.amount) filter (where x.amount > 0), 0)::bigint as charged, sum(x.amount)::bigint as gross
            from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net, (e ->> 'amount_cents')::numeric::bigint as amount
                    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e) x) l
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(p_vat_totals), case when p_total < 0 then p_total else l.charged end)::bigint as net) n
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g;
$fn$;
revoke execute on function public.small_business_split(jsonb, jsonb, bigint) from public, anon, authenticated;
grant execute on function public.small_business_split(jsonb, jsonb, bigint) to service_role;

-- as before, with the split of an invoice taken from the function above
-- restates 1549
CREATE OR REPLACE FUNCTION public.small_business_sold(p_workspace_id uuid, p_year integer)
 RETURNS TABLE(sold_at timestamp with time zone, day date, kind text, number text, currency text, counted boolean, goods bigint, services bigint, unsaid bigint, unread bigint, foreign_minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until
      from public.workspaces w where w.id = p_workspace_id
  )
  select i.issued_at, (i.issued_at at time zone ws.tz)::date, 'invoice', i.number, upper(coalesce(i.currency, ws.currency)), c.counted,
         n.goods, n.net - n.goods, n.unsaid, 0::bigint, i.total_cents::bigint
    from ws
    join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     and i.issued_at >= ws.since and i.issued_at < ws.until
    cross join lateral (select upper(coalesce(i.currency, ws.currency)) = ws.currency as counted) c
    cross join lateral public.small_business_split(i.lines, i.vat_totals, i.total_cents) n
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind, t.number, t.currency, t.currency = ws.currency,
         t.goods, t.services, 0::bigint, t.unsaid, t.total_minor
    from ws
    cross join lateral public.till_sold(ws.id, ws.since, ws.until) t;
$function$;

-- ── 3. which money came in when ──────────────────────────────────────────
-- Which part of a payment pays which invoice, for the payers [p_payer_ids] alone or for all of them (null): the text invoice_payment_shares had.
CREATE FUNCTION public.invoice_payment_shares_of(p_workspace_id uuid, p_payer_ids uuid[])
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, "position" bigint, part bigint, cents bigint, over_cents bigint, paid_at timestamp with time zone, moved_money boolean, payment_ledger_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.payer_id, x.grouped, x.invoice_id, x.pos,
         row_number() over (partition by x.payer_id, x.invoice_id order by x.pos), x.cents, x.over_cents, x.paid_at, x.moved_money, x.payment_ledger_id
    from (select t.payer_id, t.grouped, t.invoice_id, s."position" as pos, s.paid_at, s.moved_money, s.payment_ledger_id,
                 case when t.grouped then greatest(least(s.to_cents, t.to_cents) - greatest(s.from_cents, t.from_cents), 0) else s.cents end as cents,
                 case when t.grouped and t.is_last then greatest(s.to_cents - greatest(s.from_cents, t.to_cents), 0) else 0 end as over_cents
            from public.invoice_payments_standing(p_workspace_id, p_payer_ids) s
            join public.invoice_payment_targets(p_workspace_id) t on t.payer_id = s.invoice_id) x
   where x.cents <> 0 or x.over_cents <> 0;
$function$;
revoke execute on function public.invoice_payment_shares_of(uuid, uuid[]) from public, anon, authenticated;
grant execute on function public.invoice_payment_shares_of(uuid, uuid[]) to service_role;

-- as before, for every payer
-- restates 1317
CREATE OR REPLACE FUNCTION public.invoice_payment_shares(p_workspace_id uuid)
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, "position" bigint, part bigint, cents bigint, over_cents bigint, paid_at timestamp with time zone, moved_money boolean, payment_ledger_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.invoice_payment_shares_of(p_workspace_id, null);
$function$;

-- The money of each invoice, one row per payment: what vat_return_parts dates a document on receipts by. A payment of a grouping pays its
-- invoices in their order, payments recorded one by one count up to what is confirmed, and without any the match itself names the day.
-- [paid_at] is null for what is confirmed as paid while no payment says when; [by_at] is then the last day it can have come.
create function public.invoice_money_in(p_workspace_id uuid)
returns table (invoice_id uuid, n bigint, paid_at timestamptz, cents bigint, by_at timestamptz)
language sql stable security definer set search_path = public as $fn$
  with settled as materialized (
    select s.id as sid, s.issued_at, m.matched_at, e.n, nullif(e.v ->> 'invoice_id', '')::uuid as src,
           coalesce((e.v ->> 'total_cents')::numeric::bigint, 0) as owed, m.paid_cents
      from public.invoices s
      join public.invoice_matches m on m.invoice_id = s.id and m.status <> 'pending'
      cross join lateral jsonb_array_elements(case when jsonb_typeof(s.settles) = 'array' then s.settles else '[]'::jsonb end) with ordinality e(v, n)
     where s.workspace_id = p_workspace_id and s.kind = 'settlement' and s.voided_at is null
  ), allocated as (
    select st.*, least(st.owed, st.paid_cents - coalesce(sum(greatest(st.owed, 0))
             over (partition by st.sid order by st.n rows between unbounded preceding and 1 preceding), 0)) as take
      from settled st
  ), alloc as materialized (
    -- the oldest grouping wins an invoice two of them name
    select distinct on (a.src) a.src, a.take, a.matched_at, a.sid from allocated a
     where a.src is not null and a.owed > 0 and a.take > 0 order by a.src, a.issued_at, a.sid desc
  ), shares as materialized (
    -- of the groupings alone: over every payment of a large business it takes minutes
    select h.payer_id, h.invoice_id, h."position" as n, h.paid_at, h.cents
      from (select array_agg(distinct a.sid) as ids from alloc a) x cross join lateral public.invoice_payment_shares_of(p_workspace_id, x.ids) h
     where x.ids is not null and h.grouped and h.cents > 0
  ), paid as materialized (
    select i.id as invoice_id, coalesce(al.take, m.paid_cents)::bigint as cents, coalesce(al.matched_at, m.matched_at) as matched_at, al.sid
      from public.invoices i
      left join public.invoice_matches m on m.invoice_id = i.id
      left join alloc al on al.src = i.id
     where i.workspace_id = p_workspace_id and i.kind <> 'settlement' and i.voided_at is null and (al.src is not null or m.status <> 'pending')
  ), recorded as materialized (
    select r.*, coalesce(sum(r.cents) over (partition by r.invoice_id order by r.paid_at, r.id rows between unbounded preceding and 1 preceding), 0) as before,
           row_number() over (partition by r.invoice_id order by r.paid_at, r.id) as n
      from (select x.invoice_id, x.matched_at as paid_at, x.amount_cents::bigint as cents, x.id from public.invoice_match_payments x where x.workspace_id = p_workspace_id
            union all
            select c.invoice_id, c.paid_at, c.amount_cents::bigint, c.id from public.credit_note_refunds c where c.workspace_id = p_workspace_id and c.status = 'confirmed') r
  ), dated as materialized (
    select p.invoice_id, r.n, r.paid_at, least(r.cents, p.cents - r.before)::bigint as cents from paid p join recorded r on r.invoice_id = p.invoice_id where p.cents > r.before
    union all
    select p.invoice_id, h.n, h.paid_at, h.cents from paid p join shares h on h.payer_id = p.sid and h.invoice_id = p.invoice_id
     where not exists (select 1 from recorded r where r.invoice_id = p.invoice_id)
    union all
    select p.invoice_id, 1, p.matched_at, p.cents from paid p
     where p.cents > 0 and not exists (select 1 from recorded r where r.invoice_id = p.invoice_id)
       and not exists (select 1 from shares h where h.payer_id = p.sid and h.invoice_id = p.invoice_id)
  )
  select d.invoice_id, d.n, d.paid_at, d.cents, d.paid_at from dated d
  union all
  select p.invoice_id, null, null, p.cents - coalesce(d.cents, 0), p.matched_at
    from paid p left join (select x.invoice_id, sum(x.cents)::bigint as cents from dated x group by 1) d on d.invoice_id = p.invoice_id
   where p.cents > coalesce(d.cents, 0);
$fn$;
revoke execute on function public.invoice_money_in(uuid) from public, anon, authenticated;
grant execute on function public.invoice_money_in(uuid) to service_role;

-- The goods of an invoice whose VAT falls due with their delivery, per day, as vat_return_parts dates them: [goods] of [net] is what was sold as
-- goods, [unsaid] what does not say. No row where the invoice has one rule for everything it holds.
create function public.invoice_goods_due_days(p_lines jsonb, p_snapshot jsonb, p_issued date, p_credit boolean)
returns table (due_on date, gross bigint, net bigint, goods bigint, unsaid bigint)
-- without the number of rows the planner expects a thousand days of each invoice and takes seven times as long over the whole answer
language sql stable security definer rows 1 set search_path = public as $fn$
  with lines_of as materialized (
    -- materials of work abroad are part of that work
    select l, coalesce(l ->> 'vat_category', '') = 'K' as in_union from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) l
     where not public.invoice_line_abroad(l)
  ), last_day as (
    -- the last day the goods name themselves is that of goods without one; the day of goods sold inside the Union is theirs alone
    select coalesce(nullif(max(g.due_on), '-infinity'), p_issued) as d
      from public.vat_goods_due((select jsonb_agg(x.l) from lines_of x where not x.in_union), '-infinity', false) g
  )
  select g.due_on, sum(g.gross_cents)::bigint, sum(g.net_cents)::bigint, coalesce(sum(g.net_cents) filter (where k.sold = 'goods'), 0)::bigint,
         coalesce(sum(g.net_cents) filter (where k.sold not in ('goods', 'service')), 0)::bigint
    from lines_of x cross join last_day
    cross join lateral public.vat_goods_due(jsonb_build_array(x.l), case when p_credit then p_issued else last_day.d end, p_credit) g
    cross join lateral (select coalesce(public.sold_line_kind(x.l), 'general') as sold) k
   where x.in_union or coalesce(p_snapshot ->> 'vat_exigibility_goods' = 'delivery', false)
   group by 1;
$fn$;
revoke execute on function public.invoice_goods_due_days(jsonb, jsonb, date, boolean) from public, anon, authenticated;
grant execute on function public.invoice_goods_due_days(jsonb, jsonb, date, boolean) to service_role;

-- What a business sold in the year [p_year] where an invoice counts when its money comes in: the rows of small_business_sold, one for each
-- part of an invoice that was paid in the year. [state] says what a row is: 'sold', 'unpaid' for what stands open at the end of the year, or
-- today, and 'undated' for money without a day, named in each year it can belong to. With [p_rule] 'tax_due' the goods of an invoice stand on the
-- day of their delivery, an invoice that is due when it is issued on that day, and the money pays the rest.
create function public.small_business_sold_when_paid(p_workspace_id uuid, p_year integer, p_rule text default 'paid')
returns table (sold_at timestamptz, day date, kind text, number text, currency text, counted boolean, goods bigint, services bigint, unsaid bigint, unread bigint,
               foreign_minor bigint, state text)
language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until,
           upper(btrim(coalesce(w.country_code, ''))) as country,
           -- what the return dates the invoices of this business by today
           case when p_rule = 'tax_due' then (select b.rule from public.vat_tax_point_basis_on(upper(btrim(coalesce(w.country_code, ''))),
             case when w.invoice_legal ->> 'vat_tax_point' in ('standard', 'invoice', 'cash') then w.invoice_legal ->> 'vat_tax_point'
                  when w.invoice_legal ->> 'vat_exigibility' = 'invoice' then 'invoice' when w.invoice_legal ->> 'vat_exigibility' = 'payment' then 'cash' end,
             public.business_country_day(w.id)) b) end as basis
      from public.workspaces w where w.id = p_workspace_id
  ), delivered as materialized (
    select i.id, g.* from ws join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     cross join lateral public.invoice_goods_due_days(i.lines, i.legal_snapshot, (i.issued_at at time zone ws.tz)::date, i.total_cents < 0 or i.credit_of_invoice_id is not null) g
     where p_rule = 'tax_due'
       -- most invoices sell no goods: they are not taken apart line by line
       and (i.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery'
            and jsonb_path_exists(i.lines, '$[*].commercial ? (@.supply == "goods" || @.deposit.for == "goods" || @.charge.with == "goods")')
            or jsonb_path_exists(i.lines, '$[*].vat_category ? (@ == "K")'))
  ), money as materialized (
    select m.* from public.invoice_money_in(p_workspace_id) m
  ), reached as (
    select m.invoice_id, bool_or(m.paid_at is null or (m.paid_at >= ws.since and m.paid_at < ws.until)) as touched,
           sum(m.cents) filter (where m.paid_at < ws.since) as before, sum(m.cents) filter (where m.paid_at is null or m.paid_at < ws.until) as by_end
      from money m cross join ws group by 1
  ), docs as materialized (
    select i.id, i.issued_at, i.number, upper(coalesce(i.currency, ws.currency)) as currency, sign(s.gross)::int as sign, abs(s.gross) as size,
           s.gross - coalesce(g.gross, 0) as rest, s.net - coalesce(g.net, 0) as net, s.goods - coalesce(g.goods, 0) as goods, s.unsaid - coalesce(g.unsaid, 0) as unsaid,
           b.at_issue, case when b.at_issue then abs(s.gross) else least(coalesce(r.by_end, 0), abs(s.gross)) end as got,
           -- whether anything is left for the money
           g.id is null or s.gross <> g.gross or s.net <> g.net as waits
      from ws
      join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
      left join reached r on r.invoice_id = i.id
      left join (select v.id, sum(v.gross)::bigint as gross, sum(v.net)::bigint as net, sum(v.goods)::bigint as goods, sum(v.unsaid)::bigint as unsaid
                   from delivered v group by 1) g on g.id = i.id
      cross join lateral public.small_business_split(i.lines, i.vat_totals, i.total_cents) s
      cross join lateral (select p_rule = 'tax_due' and case
             -- a deposit is dated by its money alone, and what the invoice printed wins over what the business chose since
             when case when jsonb_path_exists(i.lines, '$[*].commercial.deposit.role ? (@ == "asked")')
                       then public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), ws.country)) end then false
             when i.legal_snapshot ->> 'vat_exigibility' = 'payment' then false
             when i.legal_snapshot ->> 'vat_exigibility' = 'invoice' then true
             else ws.basis <> 'receipt' end as at_issue) b
     where g.id is not null or r.touched or (i.issued_at < ws.until and (i.issued_at >= ws.since or coalesce(r.before, 0) < abs(i.total_cents)))
  ), given_up as (
    select m.invoice_id from public.invoice_matches m where m.workspace_id = p_workspace_id and m.writeoff_at is not null
    union
    select nullif(e ->> 'invoice_id', '')::uuid from public.invoices s join public.invoice_matches m on m.invoice_id = s.id and m.writeoff_at is not null
      cross join lateral jsonb_array_elements(case when jsonb_typeof(s.settles) = 'array' then s.settles else '[]'::jsonb end) e
     where s.workspace_id = p_workspace_id and s.kind = 'settlement' and s.voided_at is null
  ), parts as (
    -- never more than the invoice; money without a day comes last
    select m.invoice_id, m.paid_at as at, m.by_at, least(sum(m.cents) over w - m.cents, d.size) as since_cents, least(sum(m.cents) over w, d.size) as to_cents, d.size
      from money m join docs d on d.id = m.invoice_id and d.size > 0 and d.waits and not d.at_issue
    window w as (partition by m.invoice_id order by m.paid_at nulls last, m.n rows between unbounded preceding and current row)
    union all
    -- nothing to pay, or due when it is issued: settled by itself on that day
    select d.id, d.issued_at, d.issued_at, 0, 1, 1 from docs d where (d.size = 0 or d.at_issue) and d.waits
  ), rows_of as (
    select p.invoice_id, p.at, p.since_cents, p.to_cents, p.size, 'sold' as state from parts p cross join ws where p.at >= ws.since and p.at < ws.until and p.to_cents > p.since_cents
    union all
    select p.invoice_id, d.issued_at, p.since_cents, p.to_cents, p.size, 'undated' from parts p join docs d on d.id = p.invoice_id cross join ws
     where p.at is null and p.to_cents > p.since_cents and p.by_at >= ws.since and d.issued_at < ws.until
    union all
    select d.id, d.issued_at, d.got, d.size, d.size, 'unpaid' from docs d cross join ws
     where d.issued_at < ws.until and d.size > d.got and d.waits and not exists (select 1 from given_up g where g.invoice_id = d.id)
  )
  -- the part of each amount is what is reached with this money less what was reached before it, so the last part takes the rest
  select x.at, (x.at at time zone ws.tz)::date, 'invoice', d.number, d.currency, c.own and x.state = 'sold',
         a.goods, a.net - a.goods, a.unsaid, case when x.state = 'undated' and c.own then a.asked else 0 end::bigint,
         case when c.own then 0 else a.asked end::bigint, case when c.own then x.state else 'sold' end
    from rows_of x join docs d on d.id = x.invoice_id cross join ws
    cross join lateral (select d.currency = ws.currency as own) c
    cross join lateral (select (round(d.net::numeric * x.to_cents / x.size) - round(d.net::numeric * x.since_cents / x.size))::bigint as net,
                               (round(d.goods::numeric * x.to_cents / x.size) - round(d.goods::numeric * x.since_cents / x.size))::bigint as goods,
                               (round(d.unsaid::numeric * x.to_cents / x.size) - round(d.unsaid::numeric * x.since_cents / x.size))::bigint as unsaid,
                               round(d.rest::numeric * (x.to_cents - x.since_cents) / x.size)::bigint as asked) a
   -- what stands open in another currency is named once, in the year it was issued
   where c.own or x.state = 'sold' or d.issued_at >= ws.since
  union all
  select v.due_on::timestamp at time zone ws.tz, v.due_on, 'invoice', d.number, d.currency, d.currency = ws.currency, v.goods, v.net - v.goods, v.unsaid, 0::bigint,
         case when d.currency = ws.currency then 0 else v.gross end::bigint, 'sold'
    from ws cross join delivered v join docs d on d.id = v.id where v.due_on >= make_date(p_year, 1, 1) and v.due_on < make_date(p_year + 1, 1, 1)
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind, t.number, t.currency, t.currency = ws.currency, t.goods, t.services, 0::bigint, t.unsaid, t.total_minor, 'sold'
    from ws cross join lateral public.till_sold(ws.id, ws.since, ws.until) t;
$fn$;
revoke execute on function public.small_business_sold_when_paid(uuid, integer, text) from public, anon, authenticated;
grant execute on function public.small_business_sold_when_paid(uuid, integer, text) to service_role;

-- ── 4. the answer ────────────────────────────────────────────────────────
-- restates 1503
CREATE OR REPLACE FUNCTION public.small_business_turnover_of(p_workspace_id uuid, p_year integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the limits of a year are those in force at its end, and of the running year those of today
           least(make_date(p_year, 12, 31), (public.business_now(p_workspace_id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as on_day
      from public.workspaces w where w.id = p_workspace_id
  ), rule as materialized (
    select public.small_business_day_rule(ws.country, ws.on_day) as counts_on from ws
  ), sold as materialized (
    select s.*, row_number() over (order by s.sold_at, s.kind collate "C", s.number collate "C") as n
      from rule cross join lateral (
        select i.*, 'sold' as state from public.small_business_sold(p_workspace_id, p_year) i where rule.counts_on = 'issued'
        union all
        select p.* from public.small_business_sold_when_paid(p_workspace_id, p_year, rule.counts_on) p where rule.counts_on <> 'issued') s
  ), run as materialized (
    select s.day, sum(s.goods + s.services) over w as everything, sum(s.services) over w as services, bool_or(s.goods > 0) over w as with_goods,
           sum(case when s.kind = 'invoice' then s.goods + s.services else 0 end) over w as inv_everything,
           sum(case when s.kind = 'invoice' then s.services else 0 end) over w as inv_services,
           bool_or(s.kind = 'invoice' and s.goods > 0) over w as inv_with_goods
      from sold s where s.counted window w as (order by s.n)
  ), rows_of as (
    select t.key, t.value ->> 'effect' as effect, (t.value ->> 'cents')::bigint as cents, t.source, t.confirmed
      from ws join public.tax_reference t on t.domain = 'threshold' and t.country = ws.country and t.valid_from <= ws.on_day
       and (t.valid_to is null or t.valid_to > ws.on_day)
     where t.value ->> 'currency' = ws.currency and t.value ->> 'effect' in ('next_year', 'immediate', 'goods_next_year', 'goods_immediate')
  ), sums as (
    select coalesce(sum(s.goods), 0)::bigint as goods, coalesce(sum(s.services), 0)::bigint as services, coalesce(sum(s.unsaid), 0)::bigint as unsaid,
           coalesce(sum(s.goods) filter (where s.kind <> 'invoice'), 0)::bigint as till_goods,
           coalesce(sum(s.services) filter (where s.kind <> 'invoice'), 0)::bigint as till_services,
           coalesce(bool_or(s.goods > 0), false) as with_goods
      from sold s where s.counted
  ), limits as (
    select r.*, r.effect like 'goods\_%' as for_goods,
           case when r.effect like 'goods\_%' then 'everything' when exists (select 1 from rows_of g where g.effect like 'goods\_%') then 'services' else 'everything' end as measures
      from rows_of r
  )
  select jsonb_build_object(
    'version', 1, 'year', p_year, 'currency', ws.currency,
    'turnover_minor', sums.goods + sums.services, 'goods_minor', sums.goods, 'services_minor', sums.services,
    'till_minor', sums.till_goods + sums.till_services, 'till_goods_minor', sums.till_goods, 'till_services_minor', sums.till_services,
    -- the part of the services whose invoices do not say what they were for
    'unsaid_minor', sums.unsaid,
    'limits', (select coalesce(jsonb_agg(jsonb_build_object(
                 'key', l.key, 'effect', replace(l.effect, 'goods_', ''), 'measures', l.measures, 'for_goods', l.for_goods,
                 'limit_minor', l.cents, 'measured_minor', case l.measures when 'services' then sums.services else sums.goods + sums.services end,
                 'till_minor', case l.measures when 'services' then sums.till_services else sums.till_goods + sums.till_services end,
                 'passed_on', p.passed_on, 'passed_on_invoices', p.passed_on_invoices,
                 'till_told', exists (select 1 from public.small_business_till_told d where d.workspace_id = ws.id and d.year = p_year and d.limit_key = l.key),
                 'source', l.source, 'confirmed', l.confirmed) order by l.cents desc, l.key collate "C"), '[]'::jsonb)
                from limits l
                cross join lateral (
                  select min(r.day) filter (where case l.measures when 'services' then r.services else r.everything end > l.cents and (r.with_goods or not l.for_goods)) as passed_on,
                         min(r.day) filter (where case l.measures when 'services' then r.inv_services else r.inv_everything end > l.cents
                                                  and (r.inv_with_goods or not l.for_goods)) as passed_on_invoices
                    from run r) p
               where sums.with_goods or not l.for_goods),
    'not_counted', (select coalesce(jsonb_agg(jsonb_build_object('kind', s.kind, 'number', s.number, 'day', s.day, 'currency', s.currency,
                              'amount_minor', case when s.counted or s.state = 'undated' then s.unread else s.foreign_minor end,
                              'reason', case when s.state = 'undated' then 'payment_day' when s.counted then 'kind' else 'currency' end) order by s.n), '[]'::jsonb)
                      from sold s where s.state = 'undated' or (s.state = 'sold' and (not s.counted or s.unread <> 0))))
    -- where the day of issue counts, the answer is the one it always was
    || case when rule.counts_on = 'issued' then '{}'::jsonb
            else (select jsonb_build_object('counts_on', rule.counts_on, 'unpaid_minor', coalesce(sum(s.goods + s.services), 0), 'unpaid_count', count(*))
                    from sold s where s.state = 'unpaid') end
    from ws cross join rule cross join sums;
$function$;

revoke execute on function public.small_business_sold(uuid, integer) from public, anon, authenticated;
revoke execute on function public.invoice_payment_shares(uuid) from public, anon, authenticated;
revoke execute on function public.small_business_turnover_of(uuid, integer) from public, anon, authenticated;

select public.set_deskilo_schema_version(1563);
