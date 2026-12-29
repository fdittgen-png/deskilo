-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
         g.goods, n.net - g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, 0::bigint, i.total_cents::bigint
    from ws
    join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     and i.issued_at >= ws.since and i.issued_at < ws.until
    cross join lateral (select upper(coalesce(i.currency, ws.currency)) = ws.currency as counted) c
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(i.vat_totals), case when i.total_cents < 0 then i.total_cents
             else (select coalesce(sum((e ->> 'amount_cents')::numeric::bigint) filter (where (e ->> 'amount_cents')::numeric > 0), 0)
                     from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) end)::bigint as net) n
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
             coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid
        from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net
                from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) x) l
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g
  union all
  select r.finalized_at, (r.finalized_at at time zone ws.tz)::date, case r.kind when 'sale' then 'receipt' else 'correction' end, r.number,
         upper(r.currency), upper(r.currency) = ws.currency, s.sign * l.goods, s.sign * l.services, 0::bigint, s.sign * l.unread, s.sign * r.total_minor
    from ws
    join public.counter_receipts r on r.workspace_id = ws.id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= ws.since and r.finalized_at < ws.until
    cross join lateral (select case r.kind when 'sale' then 1 else -1 end as sign) s
    -- at the till every catalogue item is goods or not, so a line that is not goods is a service there
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold <> 'goods'), 0)::bigint as services,
             coalesce(sum(x.net) filter (where x.sold is null), 0)::bigint as unread
        from (select public.sold_line_kind(k.frozen) as sold, k.net_minor as net from public.counter_receipt_lines k
               where k.workspace_id = ws.id and k.receipt_id = r.id) x) l;
$function$
