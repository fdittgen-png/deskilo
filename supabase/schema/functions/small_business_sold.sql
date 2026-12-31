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
$function$
