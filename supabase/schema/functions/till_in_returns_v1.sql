-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_in_returns_v1(p_workspace_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      cross join lateral (select (coalesce(f.happened_at, f.created_datetime) at time zone ws.tz)::date as day) y
     where f.workspace_id = p_workspace_id and f.receipt_id in (
             select g.receipt_id from ws, public.counter_refunds g where g.workspace_id = p_workspace_id
                and coalesce(g.happened_at, g.created_datetime) >= p_from::timestamp at time zone ws.tz and coalesce(g.happened_at, g.created_datetime) < (p_to + 1)::timestamp at time zone ws.tz)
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
    'open', coalesce((select jsonb_agg(jsonb_build_object('receipt_id', o.id, 'number', o.number, 'day', o.day, 'reason', o.reason) order by o.day, public.document_number_key(o.number) collate "C", o.number collate "C", o.reason)
       from opened o), '[]'::jsonb))
    into v_out;
  return v_out;
end;
$function$
