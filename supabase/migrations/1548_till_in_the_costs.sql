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

-- ── 3. the summary of the costs counts them ──────────────────────────────
-- restates 0532: 24 of 226 lines change
CREATE OR REPLACE FUNCTION public.kpi_costs_summary(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_costs bigint; v_unresolved int; v_unqualified int;
  v_assets bigint; v_assets_on boolean;
  v_sales bigint;
  v_till bigint; v_till_on boolean; v_till_foreign boolean := false; v_till_unread boolean := false;
  v_mixed boolean;
  v_dep bigint; v_dep_known boolean := false;
  v_contracts_on boolean; v_today date;
  v_unbilled bigint; v_overdue bigint; v_ap bigint;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'purchases.operating_costs') then
    raise exception 'not allowed to read the cost figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;
  v_assets_on := public.feature_effective(p_workspace_id, 'assetRegister');

  -- One cost per line: the net plus what cannot be recovered; the gross when
  -- the recoverable share is not qualified; the gross of an untaxed line.
  with lines as (
    select l.id, l.recognition_kind, d.currency,
           case when d.kind = 'credit_note' then -1 else 1 end as sign,
           case when l.net_cents is null then l.gross_cents
                when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                else l.net_cents + l.nonrecoverable_tax_cents end as cost,
           l.net_cents is not null and l.tax_cents <> 0
             and l.nonrecoverable_tax_cents is null as unqualified
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'credit_note', 'member_receipt')
       and coalesce(d.original_date, d.received_on) between v_start and v_cut
    union all
    -- a cost booked from a movement of the bank
    select b.entry_id, 'operating', b.currency, 1, b.cost, false from public.bank_line_costs(p_workspace_id, v_start, v_cut) b
  )
  select coalesce(sum(sign * cost) filter (where recognition_kind = 'operating'), 0),
         count(*) filter (where recognition_kind = 'unresolved'),
         count(*) filter (where recognition_kind = 'operating' and unqualified),
         coalesce(sum(sign * cost) filter (where recognition_kind = 'asset' and exists (
           select 1 from public.workspace_assets a
            where a.purchase_line_id = lines.id and a.decision = 'capitalise')), 0),
         coalesce(bool_or(upper(currency) <> upper(v_currency)
                          and recognition_kind in ('operating', 'asset')), false)
    into v_costs, v_unresolved, v_unqualified, v_assets, v_mixed
    from lines;

  -- The invoiced sales of the months, net of their tax (finance.invoiced's
  -- documents: non-void, settlements left out), credit notes subtracting.
  select coalesce(sum(case when jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0
                           then i.total_cents
                           else (select sum((e ->> 'net_cents')::bigint)
                                   from jsonb_array_elements(i.vat_totals) e) end), 0),
         v_mixed or coalesce(bool_or(upper(coalesce(i.currency, v_currency)) <> upper(v_currency)), false)
    into v_sales, v_mixed
    from public.invoices i
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to;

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

  -- #2576: the book depreciation is known only when confirmed, complete,
  -- period-movement book batches in the workspace currency tile the months
  -- exactly, every row with its depreciation. A tax-only, partial,
  -- year-to-date or overlapping set is unknown, never 0.
  if v_assets_on then
    with b as (
      select vb.id, vb.period_from, vb.period_to, vb.movements, vb.complete_scope, vb.currency
        from public.asset_valuation_batches vb
       where vb.workspace_id = p_workspace_id and vb.basis = 'book' and vb.status = 'confirmed'
         and vb.period_from <= v_cut and vb.period_to >= v_start
    )
    select coalesce(count(*) > 0
             and bool_and(b.movements = 'period' and b.complete_scope
                          and upper(b.currency) = upper(v_currency)
                          and b.period_from >= v_start and b.period_to <= v_cut)
             and min(b.period_from) = v_start and max(b.period_to) = v_cut
             and sum(b.period_to - b.period_from + 1) = v_cut - v_start + 1
             and not exists (select 1 from b b1 join b b2 on b1.id < b2.id
                              and b1.period_from <= b2.period_to and b2.period_from <= b1.period_to)
             and not exists (select 1 from public.asset_valuation_rows vr
                              where vr.batch_id in (select b3.id from b b3)
                                and vr.depreciation_minor is null), false),
           (select coalesce(sum(vr.depreciation_minor), 0) from public.asset_valuation_rows vr
             where vr.batch_id in (select b4.id from b b4))
      into v_dep_known, v_dep
      from b;
  end if;

  -- #2575: what the contracts still expect in the months. An occurrence
  -- already generated counts what is left after the bills matched to it (an
  -- accepted variance is above the expectation, never below it); one not
  -- generated yet is projected from its schedule exactly as the sweep will
  -- generate it, so neither counts twice.
  v_contracts_on := public.feature_effective(p_workspace_id, 'premisesLease')
                 or public.feature_effective(p_workspace_id, 'externalRooms');
  v_today := (public.business_now(p_workspace_id) at time zone v_tz)::date;
  if v_contracts_on then
    with recursive projected as (
      select s.id, s.next_due as due_on, s.occurrences_done as done, s.every, s.unit,
             s.ends_on, s.repeat_count, s.amount_cents
        from public.expense_schedules s
       where s.workspace_id = p_workspace_id and s.origin = 'workspace_contract'
         and s.status = 'active' and s.next_due is not null
      union all
      select p.id, (p.due_on + (p.every || ' ' || p.unit)::interval)::date, p.done + 1, p.every, p.unit,
             p.ends_on, p.repeat_count, p.amount_cents
        from projected p
       where p.due_on <= v_cut
    ), expected as (
      select p.due_on, p.amount_cents::bigint as left_minor
        from projected p
       where p.due_on between v_start and v_cut
         and (p.ends_on is null or p.due_on <= p.ends_on)
         and (p.repeat_count is null or p.done < p.repeat_count)
      union all
      select o.due_on, greatest(o.amount_cents - coalesce((
               select sum(x.allocated_cents) from public.purchase_commitment_matches x
                where x.occurrence_id = o.id and x.kind in ('match', 'reversal')), 0), 0)
        from public.expense_occurrences o
        join public.expense_schedules sc on sc.id = o.schedule_id
       where sc.origin = 'workspace_contract' and o.workspace_id = p_workspace_id
         and o.status <> 'rejected' and o.due_on between v_start and v_cut
    )
    select coalesce(sum(left_minor), 0), coalesce(sum(left_minor) filter (where due_on < v_today), 0)
      into v_unbilled, v_overdue
      from expected;
    -- The forecast ladder: what is owed at the cutoff (0527's own figure,
    -- unknown on a currency mix) plus what the contracts still expect. A
    -- matched bill sits in what is owed and has left the expectation.
    v_ap := (public.kpi_purchases_summary(p_workspace_id, p_from, p_to) ->> 'ap_outstanding_minor')::bigint;
  end if;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if v_till_foreign then
    v_reasons := v_reasons || 'till_currency_mix'::text;
  end if;
  if v_till_unread then
    v_reasons := v_reasons || 'till_lines_missing'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if v_unqualified > 0 then
    v_reasons := v_reasons || 'tax_unqualified'::text;
  end if;
  if v_unresolved > 0 then
    v_reasons := v_reasons || 'unresolved_lines'::text;
  end if;
  if not v_assets_on then
    v_reasons := v_reasons || 'asset_register_off'::text;
  elsif not v_dep_known then
    v_reasons := v_reasons || 'book_coverage_incomplete'::text;
  end if;
  if not v_contracts_on then
    v_reasons := v_reasons || 'no_contracts'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'purchases.costs', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz,
    'currency', upper(v_currency),
    'operating_costs_minor', v_costs::text,
    'unresolved_lines', v_unresolved,
    'unqualified_lines', v_unqualified,
    'acquisitions_minor', case when v_assets_on then v_assets::text end,
    'net_sales_minor', v_sales::text,
    'contribution_minor', (v_sales - v_costs)::text,
    'book_depreciation_minor', case when v_dep_known then v_dep::text end,
    'after_depreciation_minor', case when v_dep_known then (v_sales - v_costs - v_dep)::text end,
    'unbilled_minor', case when v_contracts_on then v_unbilled::text end,
    'unbilled_overdue_minor', case when v_contracts_on then v_overdue::text end,
    'unbilled_upcoming_minor', case when v_contracts_on then (v_unbilled - v_overdue)::text end,
    'forecast_minor', case when v_contracts_on and v_ap is not null then (v_ap + v_unbilled)::text end,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id))
    -- a business that never sold at a till reads the answer it always had
    || case when v_till_on then jsonb_build_object('till_net_sales_minor', v_till::text) else '{}'::jsonb end;
end
$function$;

select public.set_deskilo_schema_version(1548);
