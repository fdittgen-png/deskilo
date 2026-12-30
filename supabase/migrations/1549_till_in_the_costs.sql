-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one helper, till_sold; kpi_costs_summary answers with one more field, till_net_sales_minor, where a business sold at a till)
-- An app of the last release reads the same fields as before. Its contribution and its figure after depreciation now hold the sales at the till.
-- Where a receipt cannot be counted, the three figures made of the sales are empty, which it shows as unknown.
--
-- The net sales in the summary of the costs are everything a business sold: its invoices, as before, and what its till sold.
--   * The till counts net, less its corrections, on the day of the receipt on the clock of the business.
--   * An invoice paid at the till counts once, as the invoice: the receipt of such a payment is no sale.
--   * A sale counts whether or not a VAT return holds it. The figure asks what was sold, not what was declared.
--   * A receipt in another currency, or one whose lines do not make up its total, leaves the sales unknown, each with its own reason.
--   * The receipts are read in one place, till_sold, by the limit for small businesses and by this summary.

-- ── 1. what the till sold ────────────────────────────────────────────────
-- The sales and corrections at the till from p_since up to but not including p_until, one row per receipt, net; a correction is below zero.
-- unsaid is what the lines hold without saying whether it was goods or a service; net is all three together. readable is false where the lines
-- do not add up to the total of the receipt, so that its net cannot be read from them. currency is the receipt's own: whoever sums looks at it.
create function public.till_sold(p_workspace_id uuid, p_since timestamptz, p_until timestamptz)
returns table(sold_at timestamptz, kind text, number text, currency text, readable boolean,
              goods bigint, services bigint, unsaid bigint, net bigint, total_minor bigint)
language sql stable security definer set search_path = public as $fn$
  select r.finalized_at, case r.kind when 'sale' then 'receipt' else 'correction' end, r.number, upper(r.currency), l.gross = r.total_minor,
         s.sign * l.goods, s.sign * l.services, s.sign * l.unsaid, s.sign * (l.goods + l.services + l.unsaid), s.sign * r.total_minor
    from public.counter_receipts r
    cross join lateral (select case r.kind when 'sale' then 1 else -1 end as sign) s
    -- at the till every catalogue item is goods or not, so a line that is not goods is a service there
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold <> 'goods'), 0)::bigint as services,
             coalesce(sum(x.net) filter (where x.sold is null), 0)::bigint as unsaid, coalesce(sum(x.gross), 0)::bigint as gross
        from (select public.sold_line_kind(k.frozen) as sold, k.net_minor as net, k.gross_minor as gross from public.counter_receipt_lines k
               where k.workspace_id = r.workspace_id and k.receipt_id = r.id) x) l
   where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= p_since and r.finalized_at < p_until;
$fn$;
revoke execute on function public.till_sold(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── 2. the limit for small businesses reads its receipts there ───────────
-- Its rows are the same as before; only where the receipts are read has moved.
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
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind, t.number, t.currency, t.currency = ws.currency,
         t.goods, t.services, 0::bigint, t.unsaid, t.total_minor
    from ws
    cross join lateral public.till_sold(ws.id, ws.since, ws.until) t;
$function$;
revoke execute on function public.small_business_sold(uuid, integer) from public, anon, authenticated;

-- ── 3. the summary of the costs counts them ──────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- Four places of it change: the names, the till after the invoices, the two reasons, and the new field at the end.
do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$  v_sales bigint;
$o$, $n$  v_sales bigint;
  v_till bigint; v_till_on boolean; v_till_foreign boolean := false; v_till_unread boolean := false;
$n$),
    (2, $o$     and i.kind <> 'settlement' and i.period between p_from and p_to;
$o$, $n$     and i.kind <> 'settlement' and i.period between p_from and p_to;

  -- What the till sold in the same months, net, by the day of the receipt on the clock of the business. A receipt that cannot be
  -- counted leaves the sales unknown, and with them what is worked out from them; the costs stay as they are.
  v_till_on := exists (select 1 from public.counter_receipts r
                        where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.kind = 'sale');
  if v_till_on then
    select coalesce(sum(t.net), 0), coalesce(bool_or(t.currency <> upper(v_currency)), false), coalesce(bool_or(not t.readable), false)
      into v_till, v_till_foreign, v_till_unread
      from public.till_sold(p_workspace_id, v_start::timestamp at time zone v_tz, (v_cut + 1)::timestamp at time zone v_tz) t;
    if v_till_foreign or v_till_unread then
      v_till := null;
    end if;
    v_sales := v_sales + v_till;
  end if;
$n$),
    (3, $o$  if p_to >= v_now_month then
$o$, $n$  if v_till_foreign then
    v_reasons := v_reasons || 'till_currency_mix'::text;
  end if;
  if v_till_unread then
    v_reasons := v_reasons || 'till_lines_missing'::text;
  end if;
  if p_to >= v_now_month then
$n$),
    (4, $o$    'computed_at', public.business_now(p_workspace_id));
end$o$, $n$    'computed_at', public.business_now(p_workspace_id))
    -- a business that never sold at a till reads the answer it always had
    || case when v_till_on then jsonb_build_object('till_net_sales_minor', v_till::text) else '{}'::jsonb end;
end$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_costs_summary(uuid, text, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1549: place % of kpi_costs_summary is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;
revoke execute on function public.kpi_costs_summary(uuid, text, text) from public, anon;

select public.set_deskilo_schema_version(1549);
