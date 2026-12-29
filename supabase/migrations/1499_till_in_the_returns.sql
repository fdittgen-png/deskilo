-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one column on vat_declarations; vat_return_entries.invoice_id may be empty; one index on counter_refunds; four new functions for apps,
--  till_in_returns_v1, till_report_months_v1, till_sales_not_in_returns_v1 and vat_declaration_take_till_v1; helpers; vat_return_amounts and
--  till_sales_left_out_v1 restated; vat_return_summary and kpi_finance_summary patched)
-- An app of the last release says the right thing on its VAT return. Its French sales report still holds no sale of the till: beside a month
-- that has some it says that it could not read how many are missing. Its files written from the documents hold none either and say nothing of it
-- until the app is updated: they and the French report are made on the device from the documents of a year, which every export reads the same way.
--
-- What is sold at the till stands in the VAT return, in the French sales report and in the financial figures.
--   * Sales and corrections count with the rate and the category frozen on their lines, each on its own local day, whether or not somebody
--     closed that day. Money given back changes no tax: the correction did. An invoice paid at the till counts through the invoice alone.
--   * In the return the till is one amount per day, rate and category, without the id of an invoice. A receipt that arrives after its period
--     was declared is a correction in the next return, as a late invoice is.
--   * A return declared before this file ran keeps its figures. What was sold at the till in its period stays listed as left out, until the
--     owner takes it into the next return.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once: %', left(p_old, 80) using errcode = 'DKN02';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── the mark on the returns declared before the till stood in them ───────
do $mark$
begin
  if not exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = 'vat_declarations' and c.column_name = 'till_left_out') then
    -- audience: all row readers (what a declared return leaves out is as readable as the return)
    alter table public.vat_declarations add column till_left_out boolean not null default false;
    -- The stamp of the system columns rests meanwhile: nobody changed these returns.
    alter table public.vat_declarations disable trigger zz_system_columns_stamp;
    update public.vat_declarations set till_left_out = true where status = 'filed';
    alter table public.vat_declarations enable trigger zz_system_columns_stamp;
  end if;
end
$mark$;
comment on column public.vat_declarations.till_left_out is
  'True for a return declared while returns knew nothing of the till: the till''s sales of its period stay out of every return and are listed as left out, until the owner takes them into the next return as a correction. Never set on a return declared later.';
alter table public.vat_return_entries alter column invoice_id drop not null;
comment on column public.vat_return_entries.invoice_id is
  'The invoice, or the purchase of an input; empty for the sales and corrections at the till, declared as one amount per day, rate and category.';
create index if not exists counter_refunds_made on public.counter_refunds (workspace_id, created_datetime);

-- ── which receipts the returns count ─────────────────────────────────────
-- Whether a day lies in a return declared before the till stood in returns, and not taken in since.
create or replace function public.till_day_undeclared(p_workspace_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.vat_declarations d
                  where d.workspace_id = p_workspace_id and d.till_left_out and d.status = 'filed' and p_day between d.period_start and d.period_end);
$fn$;

-- The sales and corrections at the till of p_from to p_to, on the days the books date them (till_book_receipts), each with whether the returns
-- leave it out: its period was declared without the till, it is in another currency than the returns, or the business declares the sales tax of
-- a state, of which a receipt freezes neither the state nor the authorities.
create or replace function public.till_return_receipts(p_workspace_id uuid, p_from date, p_to date)
returns table(id uuid, kind text, number text, currency text, day date, total_minor bigint, sale_id uuid, subject_id uuid,
              site_id uuid, till_name text, day_open boolean, left_out boolean)
language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) = 'US' as states
      from public.workspaces w where w.id = p_workspace_id
  ), shut as materialized (
    select d.period_start, d.period_end from public.vat_declarations d
     where d.workspace_id = p_workspace_id and d.till_left_out and d.status = 'filed'
  )
  select r.id, r.kind, r.number, r.currency, y.day, r.total_minor, coalesce(r.corrects_receipt_id, r.id), coalesce(r.financial_subject_id, o.financial_subject_id),
         t.site_id, t.name, s.id is not null and s.day_close_id is null,
         ws.states or upper(r.currency) <> ws.currency or exists (select 1 from shut where y.day between shut.period_start and shut.period_end)
    from ws
    join public.counter_receipts r on r.workspace_id = ws.id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= p_from::timestamp at time zone ws.tz and r.finalized_at < (p_to + 1)::timestamp at time zone ws.tz
    left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
    left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
    left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
    cross join lateral (select (r.finalized_at at time zone ws.tz)::date as day) y;
$fn$;

-- What the till adds to the output side of a return: one row per day, rate and category, the corrections apart as credit notes are.
create or replace function public.till_vat_amounts(p_workspace_id uuid, p_from date, p_to date)
returns table(tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
language sql stable security definer set search_path = public as $fn$
  select x.day, x.percent, x.category, x.back, sum(x.gross)::bigint, sum(x.net)::bigint
    from (select r.day, k.percent, r.kind = 'correction' as back,
                 coalesce(case when k.percent = 0 and public.vat_return_states_apart(w.country_code)
                               then nullif(public.vat_return_untaxed_category(l.frozen, '', w.country_code), '') end,
                          nullif(l.frozen ->> 'vat_category', ''),
                          case when k.percent > 0 then 'S' when w.vat_regime = 'vat_registered' then 'S' when w.vat_regime = 'exempt' then 'E' else 'O' end) as category,
                 case when r.kind = 'correction' then -l.gross_minor else l.gross_minor end as gross,
                 case when r.kind = 'correction' then -l.net_minor else l.net_minor end as net
            from public.workspaces w
            cross join lateral public.till_return_receipts(w.id, p_from, p_to) r
            join public.counter_receipt_lines l on l.workspace_id = w.id and l.receipt_id = r.id
            cross join lateral (select coalesce(trim_scale((l.frozen ->> 'vat_percent')::numeric), 0) as percent) k
           where w.id = p_workspace_id and not r.left_out) x
   group by 1, 2, 3, 4
  having sum(x.gross) <> 0 or sum(x.net) <> 0;
$fn$;

-- restates 1412: the amounts of the invoices as they were, and the till's after them
create or replace function public.vat_return_amounts(p_workspace_id uuid, p_start date, p_end date)
returns table(invoice_id uuid, tax_point date, percent numeric, category text, credit_note boolean, gross_cents bigint, net_cents bigint)
language sql stable security definer set search_path = public as $fn$
  select x.invoice_id, x.tax_point, x.percent, x.category, x.credit_note, x.gross_cents, x.net_cents
    from (select a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note, sum(a.gross_cents)::bigint as gross_cents, sum(a.net_cents)::bigint as net_cents,
                 min(a.n) as n
            from public.vat_return_parts(p_workspace_id, p_start, p_end)
                   with ordinality a (invoice_id, tax_point, percent, category, credit_note, gross_cents, net_cents, at_delivery, n)
           group by a.invoice_id, a.tax_point, a.percent, a.category, a.credit_note
          having sum(a.gross_cents) <> 0 or sum(a.net_cents) <> 0
          union all
          -- the till: no invoice behind it
          select null, t.tax_point, t.percent, t.category, t.credit_note, t.gross_cents, t.net_cents, null
            from public.till_vat_amounts(p_workspace_id, p_start, p_end) t) x
   order by x.n nulls last, x.tax_point, x.credit_note, x.percent desc, x.category collate "C"
$fn$;

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;

do $patch$
declare
  v_def text;
begin
  -- how much of a line was sold at the till; a line without such a sale stays as it was
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.vat_return_summary(uuid, date, date)'::regprocedure),
    $a$           count(distinct a.invoice_id)::int as n
$a$, $n$           count(distinct a.invoice_id)::int as n,
           coalesce(sum(a.gross_cents) filter (where a.direction = 'output' and a.invoice_id is null), 0)::bigint as till
$n$),
    $a$                          then jsonb_build_object('direction', 'input')
                          else '{}'::jsonb end
$a$, $n$                          then jsonb_build_object('direction', 'input')
                          else '{}'::jsonb end
                     || case when j.till <> 0 then jsonb_build_object('till_gross_cents', j.till) else '{}'::jsonb end
$n$);
  -- by place, not by line: the function is older than the text it is kept as
  v_def := pg_temp.place_replace(pg_get_functiondef('public.kpi_finance_summary(uuid, text, text)'::regprocedure),
    $p$'computed_at',\s*now\(\)\s*\);$p$, $n$'computed_at', now()) || public.kpi_till_figures(p_workspace_id, v_start, v_end, v_currency);$n$);
  if v_def is null then raise exception 'place not found once: computed_at' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- ── what a page says about the till beside a return, and the French report ──
-- What the returns leave out of the till, for a page that shows a return.
create or replace function public.till_sales_not_in_returns_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid default null)
returns table(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
language plpgsql stable security definer set search_path = public as $fn$
#variable_conflict use_column
declare
  v_unassigned boolean;
begin
  -- one of the two rights is enough; without the one, the refusal is about the other
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  if p_issuer_site_id is not null and not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  v_unassigned := p_issuer_site_id is not null and public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  return query
    select r.currency,
           count(*) filter (where r.kind = 'sale'), coalesce(sum(r.total_minor) filter (where r.kind = 'sale'), 0)::bigint,
           count(*) filter (where r.kind = 'correction'), coalesce(sum(r.total_minor) filter (where r.kind = 'correction'), 0)::bigint
      from public.till_return_receipts(p_workspace_id, p_from, p_to) r
     where r.left_out and (p_issuer_site_id is null or r.site_id = p_issuer_site_id or (r.site_id is null and v_unassigned))
     group by r.currency
     order by r.currency;
end;
$fn$;

-- The question of an app of the last release, which does not say whether it asks for its VAT return or for its French sales
-- report. The answer is the one for the return, which holds the till now: naming those sales as missing would have them added twice. The French
-- report that app writes holds none of them and is made for one whole month of the business, so for such a month with sales at the till the
-- question is refused, and the app says that it does not know how many are missing instead of saying nothing.
-- restates 1425
create or replace function public.till_sales_left_out_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid default null)
returns table(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_issuer_site_id is null and p_from = date_trunc('month', p_from)::date and p_to = (p_from + make_interval(months => 1))::date - 1
     and exists (select 1 from public.workspaces w where w.id = p_workspace_id and upper(btrim(w.country_code)) = 'FR')
     and exists (select 1 from public.till_return_receipts(p_workspace_id, p_from, p_to) r where not r.left_out) then
    raise exception 'update the app first: its French sales report does not hold the sales at the till' using errcode = 'DKN02', detail = 'app_outdated';
  end if;
  return query select * from public.till_sales_not_in_returns_v1(p_workspace_id, p_from, p_to, p_issuer_site_id);
end;
$fn$;

-- Every sale and correction at the till of a period: what a file written from the documents alone does not hold.
create or replace function public.till_sales_not_in_documents_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid default null)
returns table(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
language plpgsql stable security definer set search_path = public as $fn$
#variable_conflict use_column
declare
  v_unassigned boolean;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  if p_issuer_site_id is not null and not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown';
  end if;
  v_unassigned := p_issuer_site_id is not null and public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
  return query
    select r.currency,
           count(*) filter (where r.kind = 'sale'), coalesce(sum(r.total_minor) filter (where r.kind = 'sale'), 0)::bigint,
           count(*) filter (where r.kind = 'correction'), coalesce(sum(r.total_minor) filter (where r.kind = 'correction'), 0)::bigint
      from public.till_return_receipts(p_workspace_id, p_from, p_to) r
     where p_issuer_site_id is null or r.site_id = p_issuer_site_id or (r.site_id is null and v_unassigned)
     group by r.currency
     order by r.currency;
end;
$fn$;

-- What the returns of a period hold of the till: how much, which days nobody closed yet, and for the French sales report the sales per day,
-- kind of supply and rate, the money for services, and the receipts that report cannot sort. A receipt names its customer and not whether that
-- is a business, so the customer's own statement decides; a sale to a business that was taken back whole is no sale any more.
create or replace function public.till_in_returns_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, w.invoice_legal ->> 'customer_capacity' as capacity
      from public.workspaces w where w.id = p_workspace_id
  ), mine as materialized (
    select r.* from public.till_return_receipts(p_workspace_id, p_from, p_to) r where not r.left_out
  ), refunds as materialized (
    -- the money given back on a correction up to the end of a day, and before that day
    select f.receipt_id, y.day, sum(sum(f.amount_minor)) over w as cum, sum(sum(f.amount_minor)) over w - sum(f.amount_minor) as before
      from ws, public.counter_refunds f
      cross join lateral (select (f.created_datetime at time zone ws.tz)::date as day) y
     where f.workspace_id = p_workspace_id and f.receipt_id in (
             select g.receipt_id from ws, public.counter_refunds g where g.workspace_id = p_workspace_id
                and g.created_datetime >= p_from::timestamp at time zone ws.tz and g.created_datetime < (p_to + 1)::timestamp at time zone ws.tz)
     group by f.receipt_id, y.day window w as (partition by f.receipt_id order by y.day)
  ), wanted as materialized (
    select m.id, m.number, m.kind, m.day, m.total_minor, m.sale_id, m.subject_id, true as sold from mine m
    union all
    select k.id, k.number, k.kind, null, k.total_minor, k.corrects_receipt_id, coalesce(k.financial_subject_id, o.financial_subject_id), false
      from ws, public.counter_receipts k join public.counter_receipts o on o.id = k.corrects_receipt_id
     where k.workspace_id = p_workspace_id and k.id in (select f.receipt_id from refunds f) and k.id not in (select m.id from mine m)
       and upper(k.currency) = ws.currency
  ), sorted as materialized (
    select w.*, c.capacity,
           c.capacity <> 'consumer' and (select s.total_minor from public.counter_receipts s where s.id = w.sale_id)
             = (select sum(k.total_minor) from public.counter_receipts k where k.workspace_id = p_workspace_id and k.corrects_receipt_id = w.sale_id and k.state = 'finalized') as undone
      from ws, wanted w
      left join public.members m on m.workspace_id = p_workspace_id and m.id = w.subject_id
      cross join lateral (select case when w.subject_id is null then 'consumer'
                                      when m.customer_capacity in ('business', 'consumer') then m.customer_capacity
                                      when ws.capacity in ('business', 'consumer') then ws.capacity else 'unknown' end as capacity) c
  ), parts as materialized (
    select s.id, s.kind, s.day, s.sold, s.number, s.total_minor, k.goods, k.percent, coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S') as category,
           sum(l.net_minor)::bigint as net, sum(l.tax_minor)::bigint as tax, sum(l.gross_minor)::bigint as gross
      from sorted s join public.counter_receipt_lines l on l.workspace_id = p_workspace_id and l.receipt_id = s.id
      cross join lateral (select coalesce(coalesce(l.frozen #>> '{commercial,supply}', l.frozen ->> 'supply') = 'goods', false) as goods,
                                 coalesce(trim_scale((l.frozen ->> 'vat_percent')::numeric), 0) as percent) k
     where s.capacity = 'consumer'
     group by s.id, s.kind, s.day, s.sold, s.number, s.total_minor, k.goods, k.percent, coalesce(nullif(l.frozen ->> 'vat_category', ''), 'S')
  ), opened as materialized (
    select s.id, s.number, s.day, case s.capacity when 'business' then 'till_sale_to_business' else 'capacity_unknown' end as reason
      from sorted s where s.sold and s.capacity <> 'consumer' and not coalesce(s.undone, false)
    union all
    -- no kind of sale is read from a zero rate on goods
    select distinct p.id, p.number, p.day, 'goods_zero_rate_unsupported' from parts p where p.sold and p.goods and p.percent <= 0 and p.gross <> 0
    union all
    -- a part of the money for goods and services together belongs to neither by any rule
    select p.id, p.number, f.day, 'missing_receipt_allocation'
      from (select id, number, total_minor from parts group by 1, 2, 3 having bool_or(goods) and not bool_and(goods)) p
      join refunds f on f.receipt_id = p.id where f.day between p_from and p_to and (f.cum < p.total_minor or f.before > 0)
  ), money (day, percent, gross, tax) as (
    -- a sale at the till is paid whole when it is made
    select p.day, p.percent, p.gross, p.tax from parts p where p.sold and p.kind = 'sale' and not p.goods and p.id not in (select o.id from opened o)
    union all
    -- each rate takes its share of the money given back so far; the whole gives the frozen amounts back
    select b.day, b.percent, -(b.now_gross - b.then_gross), -(b.now_tax - b.then_tax)
      from (select f.day, g.percent, g.goods, s.now_gross, s.then_gross,
                   case when f.cum = g.total_minor then g.tax else s.now_gross - public.vat_split_net(s.now_gross, g.percent) end as now_tax,
                   case when f.before = 0 then 0 else s.then_gross - public.vat_split_net(s.then_gross, g.percent) end as then_tax
              from (select p.*, sum(p.gross) over (partition by p.id order by p.goods, p.percent desc, p.category collate "C") as upto from parts p where p.kind = 'correction') g
              join refunds f on f.receipt_id = g.id
              cross join lateral (select round(g.upto * f.cum / g.total_minor)::bigint - round((g.upto - g.gross) * f.cum / g.total_minor)::bigint as now_gross,
                                         round(g.upto * f.before / g.total_minor)::bigint - round((g.upto - g.gross) * f.before / g.total_minor)::bigint as then_gross) s
             where f.day between p_from and p_to and not public.till_day_undeclared(p_workspace_id, f.day)
               and g.id not in (select o.id from opened o)) b
     where not b.goods
  )
  select jsonb_build_object(
    'currency', (select ws.currency from ws),
    'sales', (select count(*) from mine m where m.kind = 'sale'),
    'sales_cents', (select coalesce(sum(m.total_minor), 0) from mine m where m.kind = 'sale'),
    'corrections', (select count(*) from mine m where m.kind = 'correction'),
    'corrections_cents', (select coalesce(sum(m.total_minor), 0) from mine m where m.kind = 'correction'),
    'not_closed', coalesce((select jsonb_agg(jsonb_build_object('day', g.day, 'till', g.till_name, 'count', g.n, 'total_cents', g.total) order by g.day, g.till_name collate "C")
       from (select m.day, m.till_name, count(*) as n, sum(m.total_minor)::bigint as total from mine m where m.kind = 'sale' and m.day_open group by 1, 2) g), '[]'::jsonb),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', g.day, 'goods', g.goods, 'percent', g.percent, 'net_cents', g.net, 'tax_cents', g.tax, 'receipts', g.n)
                                       order by g.day, g.percent desc, g.goods)
       from (select p.day, p.goods, p.percent, count(distinct p.id) as n, sum(case when p.kind = 'correction' then -p.net else p.net end)::bigint as net,
                    sum(case when p.kind = 'correction' then -p.tax else p.tax end)::bigint as tax
               from parts p where p.sold and p.id not in (select o.id from opened o) group by 1, 2, 3) g), '[]'::jsonb),
    'money', coalesce((select jsonb_agg(jsonb_build_object('day', g.day, 'percent', g.percent, 'gross_cents', g.gross, 'tax_cents', g.tax) order by g.day, g.percent desc)
       from (select m.day, m.percent, sum(m.gross)::bigint as gross, sum(m.tax)::bigint as tax from money m group by 1, 2 having sum(m.gross) <> 0 or sum(m.tax) <> 0) g), '[]'::jsonb),
    'open', coalesce((select jsonb_agg(jsonb_build_object('receipt_id', o.id, 'number', o.number, 'day', o.day, 'reason', o.reason) order by o.day, o.number collate "C", o.reason)
       from opened o), '[]'::jsonb))
    into v_out;
  return v_out;
end;
$fn$;

-- The first day of every month the French sales report has something of the till for, the latest first. It hops from month to month over the
-- index instead of reading every receipt.
create or replace function public.till_report_months_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  return coalesce((
    with recursive sold as (
      select (select min(r.finalized_at) from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')) as at
      union all
      select (select min(r.finalized_at) from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
                 and r.finalized_at >= (date_trunc('month', s.at at time zone v_tz) + make_interval(months => 1)) at time zone v_tz)
        from sold s where s.at is not null
    ), days as (
      select (s.at at time zone v_tz)::date as day from sold s where s.at is not null
      union select (f.created_datetime at time zone v_tz)::date from public.counter_refunds f where f.workspace_id = p_workspace_id
    )
    select jsonb_agg(m.first order by m.first desc)
      from (select distinct date_trunc('month', d.day)::date as first from days d where not public.till_day_undeclared(p_workspace_id, d.day)) m), '[]'::jsonb);
end;
$fn$;

-- The owner takes what was sold at the till in a period declared without it into the next return, as the correction any later change of a
-- declared period is. The declared return itself keeps its figures. False when it was taken in before.
create or replace function public.vat_declaration_take_till_v1(p_declaration_id uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  d public.vat_declarations;
  v_me uuid;
begin
  select * into d from public.vat_declarations x where x.id = p_declaration_id for update;
  v_me := public.command_actor(d.workspace_id, 'viewFinances', 'vatDeclarations', 'you may not change what the next VAT return corrects');
  if not exists (select 1 from public.members m where m.id = v_me and (m.is_owner or coalesce(m.co_owner, 'none') = 'active')) then
    raise exception 'only the owner changes what the next VAT return corrects' using errcode = 'DKN01';
  end if;
  if not d.till_left_out then return false; end if;
  update public.vat_declarations set till_left_out = false where id = d.id;
  return true;
end;
$fn$;

-- ── the financial figures ────────────────────────────────────────────────
-- What the till adds to the finance figures of a time: its sales with the corrections taken off, and the money it took for them less what it
-- gave back. An invoice paid at the till is in the collected money already. Nothing for a business that never sold at a till.
create or replace function public.kpi_till_figures(p_workspace_id uuid, p_since timestamptz, p_until timestamptz, p_currency text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when not exists (select 1 from public.counter_receipts r where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind = 'sale') then '{}'::jsonb
    else (
      with sold as materialized (
        select r.id, r.kind, r.total_minor from public.counter_receipts r
         where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction') and upper(r.currency) = upper(p_currency)
           and r.finalized_at >= p_since and r.finalized_at < p_until)
      select jsonb_build_object(
        'till_sales_minor', (select coalesce(sum(case when s.kind = 'sale' then s.total_minor else -s.total_minor end), 0)::text from sold s),
        'till_corrections_minor', (select coalesce(sum(s.total_minor), 0)::text from sold s where s.kind = 'correction'),
        'till_sales', (select count(*) from sold s where s.kind = 'sale'),
        'till_received_minor', (
          (select coalesce(sum(t.amount_minor), 0) from sold s join public.counter_tenders t on t.workspace_id = p_workspace_id and t.receipt_id = s.id and t.state = 'accepted'
            where s.kind = 'sale')
          - (select coalesce(sum(f.amount_minor), 0) from public.counter_refunds f join public.counter_receipts k on k.id = f.receipt_id and upper(k.currency) = upper(p_currency)
              where f.workspace_id = p_workspace_id and f.created_datetime >= p_since and f.created_datetime < p_until))::text)) end;
$fn$;

revoke execute on function public.till_day_undeclared(uuid, date) from public, anon, authenticated;
revoke execute on function public.till_return_receipts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.till_vat_amounts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.vat_return_amounts(uuid, date, date) from public, anon, authenticated;
revoke execute on function public.kpi_till_figures(uuid, timestamptz, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.till_sales_left_out_v1(uuid, date, date, uuid) from public, anon;
grant execute on function public.till_sales_left_out_v1(uuid, date, date, uuid) to authenticated;
revoke execute on function public.till_sales_not_in_returns_v1(uuid, date, date, uuid) from public, anon;
grant execute on function public.till_sales_not_in_returns_v1(uuid, date, date, uuid) to authenticated;
revoke execute on function public.till_sales_not_in_documents_v1(uuid, date, date, uuid) from public, anon;
grant execute on function public.till_sales_not_in_documents_v1(uuid, date, date, uuid) to authenticated;
revoke execute on function public.till_in_returns_v1(uuid, date, date) from public, anon;
grant execute on function public.till_in_returns_v1(uuid, date, date) to authenticated;
revoke execute on function public.till_report_months_v1(uuid) from public, anon;
grant execute on function public.till_report_months_v1(uuid) to authenticated;
revoke execute on function public.vat_declaration_take_till_v1(uuid) from public, anon;
grant execute on function public.vat_declaration_take_till_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1499);
