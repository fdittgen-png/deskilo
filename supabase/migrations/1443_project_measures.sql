-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the registry restated with two more figures, the batch reader patched to answer them, three functions added; nothing
--  stored changes. An app of the last release asks for neither figure and reads every other answer as before)
--
-- Two figures over all projects of a business, for whole months YYYY-MM.
--
--   * projects.hours (kpi_project_hours): the time posted by the day of the work, up to today, with the part of it that is
--     billed for; in all, by project and by person. The work of a supplier is one line of its own that names nobody. The
--     answer holds no amount and says of no cost that there is one.
--   * projects.margin (kpi_project_margin): what was invoiced before VAT less what the work cost before VAT; in all and by
--     project. An invoice counts whole in the month it was issued, a credit note lowers the sales of its own month, a cost
--     counts by the day of the work and a supplier's bill by its date.
--
-- What is posted, billed for, invoiced and a cost is what project_overview says of one project. A cost typed only with VAT is
-- in no sum: it is counted (costs_with_vat), and where there is one there is no margin, for it would be too high. A document
-- in another currency without a rate is in no sum either and counted (other_currency).
--
-- Rights: the project book (issueInvoices, invoicing without a subscription on) for the hours; for the margin managePurchases
-- and viewFinances beside it. Refusals: 42501 for a reader without the right, for an assistant's token and while the
-- Overview, whose page shows the figures, is off; DKN01 while the projects are off, 22023 for months that are none, DKB02
-- for more months than one answer takes (kpi.finance_range_months).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the registry ────────────────────────────────────────────────────────────────────────────────────────
-- restates 1370: two more figures
create or replace function public.kpi_registry()
returns jsonb language sql immutable set search_path = public as $$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":2,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sessions.places_booked_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"sessions.passes_ending":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","manageServices"]},"sessions.fill_rate":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.attendance":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.no_shows":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.late_cancellations":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.waiting_length":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.sales_invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"sessions.sales_received":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"sessions.value":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"financial","permissions":["viewAnalytics","viewFinances"],"min_cohort":5},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.counter_today":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_quotes":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.open_payables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sessions.appointments_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"stock.below_minimum":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewStock"]},"projects.hours":{"version":1,"unit":"minutes","aggregation":"sum","date_basis":"work_day","coverage":"current_records","disclosure":"aggregate_operational","permissions":["viewAnalytics","issueInvoices"]},"projects.margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month_and_work_day","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances","issueInvoices","managePurchases"]}}'::jsonb
$$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

-- ── what the two have in common ─────────────────────────────────────────────────────────────────────────
-- p_scope is the answer of kpi_overview_scope, which each of the two asks for itself: it judges who asks and the months, so
-- a stranger does not learn whether the function is on.
create function public.kpi_project_scope(p_workspace_id uuid, p_scope jsonb, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_months int := (public.setting_value(null, 'kpi.finance_range_months') #>> '{}')::int;
  v_first date := to_date(p_from, 'YYYY-MM');
  v_after date := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date;
begin
  perform public.require_overview_functions(p_workspace_id, array['standaloneInvoicing']);
  if v_after > v_first + make_interval(months => v_months + 1) then
    perform public.refuse('DKB02', '{"reason": "months"}'::jsonb, 'these are too many months for one answer');
  end if;
  return (p_scope - 'current') || jsonb_build_object('version', 1, 'from', p_from, 'to', p_to, 'first_day', v_first,
    'cutoff', v_after - 1, 'over', v_after <= public.workspace_today(p_workspace_id));
end
$$;
revoke execute on function public.kpi_project_scope(uuid, jsonb, text, text) from public, anon, authenticated;
comment on function public.kpi_project_scope(uuid, jsonb, text, text) is
  'The days a figure over all projects is read in, for a caller who may read it, while the function is on.';

-- ── the hours ───────────────────────────────────────────────────────────────────────────────────────────
create function public.kpi_project_hours(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_project_scope(p_workspace_id,
    public.kpi_overview_scope(p_workspace_id, 'projects.hours', p_from, p_to), p_from, p_to);
  v_answer jsonb;
begin
  with entry as materialized (
    select x.project, x.worker, x.supplier is not null as external, x.minutes,
           case when s.state <> 'not_billable' then x.minutes else 0 end as billed
      from public.project_entries x
      join public.project_entry_state(p_workspace_id) s on s.entry = x.id
     where x.workspace_id = p_workspace_id and x.kind = 'Time' and x.review is null
       and x.day between (v_scope ->> 'first_day')::date
                     and least((v_scope ->> 'cutoff')::date, public.workspace_today(p_workspace_id))
  )
  select jsonb_build_object(
      'minutes', (select coalesce(sum(minutes), 0) from entry),
      'billable_minutes', (select coalesce(sum(billed), 0) from entry),
      'projects', (select coalesce(jsonb_agg(jsonb_build_object('project_id', g.project, 'title', p.title, 'minutes', g.minutes,
                            'billable_minutes', g.billed) order by g.minutes desc, p.title, g.project), '[]')
                     from (select project, sum(minutes) minutes, sum(billed) billed from entry group by 1) g
                     join public.freelance_projects p on p.id = g.project),
      -- whose work it is, a supplier's without a name: who supplies is the purchases' to tell
      'people', (select coalesce(jsonb_agg(jsonb_build_object('member_id', g.worker, 'external', g.external, 'minutes', g.minutes,
                            'billable_minutes', g.billed) order by g.minutes desc, g.external, g.worker), '[]')
                   from (select case when not external then worker end worker, external, sum(minutes) minutes, sum(billed) billed
                           from entry group by 1, 2) g))
    into v_answer;
  return jsonb_build_object('kpi', 'projects.hours') || (v_scope - array['currency', 'first_day', 'over']) || v_answer
    || jsonb_build_object(
      'quality', case when (v_scope ->> 'over')::boolean then '[]'::jsonb else '["partial"]' end,
      'reasons', case when (v_scope ->> 'over')::boolean then '[]'::jsonb else '["period_not_over"]' end,
      'computed_at', now());
end
$$;
revoke execute on function public.kpi_project_hours(uuid, text, text) from public, anon;
grant execute on function public.kpi_project_hours(uuid, text, text) to authenticated;
comment on function public.kpi_project_hours(uuid, text, text) is
  'The hours posted on all projects in whole months, by the day of the work: in all, by project and by person.';

-- ── the margin ──────────────────────────────────────────────────────────────────────────────────────────
create function public.kpi_project_margin(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_project_scope(p_workspace_id,
    public.kpi_overview_scope(p_workspace_id, 'projects.margin', p_from, p_to), p_from, p_to);
  v_money text := v_scope ->> 'currency';
  v_minor numeric := power(10, public.currency_minor_digits(v_money));
  v_first date := (v_scope ->> 'first_day')::date;
  v_last date := (v_scope ->> 'cutoff')::date;
  v_total jsonb;
  v_projects jsonb;
  v_with_vat bigint;
  v_other bigint;
begin
  with named as (
    -- the invoices of the work and of the orders of a project: a draft and an order are of one project, so is their invoice
    select x.project, d.issued_invoice_id as invoice
      from public.project_entries x
      join public.project_entry_state(p_workspace_id) s on s.entry = x.id and s.state = 'invoiced'
      join public.standalone_invoice_drafts d on d.workspace_id = p_workspace_id and d.id = x.invoice
     where x.workspace_id = p_workspace_id
    union
    select o.project_id, i.invoice_id
      from public.customer_orders o join public.customer_order_invoicings i on i.order_id = o.id
     where o.workspace_id = p_workspace_id and o.project_id is not null and o.status in ('confirmed', 'invoiced')
       and public.customer_orders_readable(p_workspace_id)
  ), document as (
    -- a voided or replaced invoice was no sale: neither it nor its credit notes count
    select n.project, i.currency, coalesce(public.kpi_invoice_net(c.vat_totals), c.total_cents) as net,
           coalesce(to_date(nullif(c.period, ''), 'YYYY-MM'), (c.issued_at at time zone (v_scope ->> 'timezone'))::date) as day
      from named n
      join public.invoices i on i.workspace_id = p_workspace_id and i.id = n.invoice
       and i.voided_at is null and i.settled_by_invoice_id is null
      join public.invoices c on c.workspace_id = p_workspace_id and c.voided_at is null
       and (c.id = i.id or c.credit_of_invoice_id = i.id)
  ), bill as (
    -- the bills of the purchase orders of a project, less their credit notes; one that an entry names is in the cost of that entry
    select o.project_id as project, n.with_vat, case when upper(d.currency) = v_money then n.net
             else public.money_at_rate(n.net, d.currency, v_money, (select x.rate from public.document_exchange_rates x
               where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
                 and x.currency = d.currency and x.functional_currency = v_money)) end as net
      from public.purchase_orders o
      join public.purchase_documents d on d.workspace_id = p_workspace_id and d.purchase_order_id = o.id
       and d.kind = 'bill' and d.state in ('approved', 'pending')
      cross join lateral (
        -- a line that does not say its amount before VAT stands in no sum
        select public.purchase_billed_net_cents(d.id)
                 - coalesce(sum(case when b.id = d.id then l.gross_cents else -l.gross_cents end), 0)::bigint as net,
               count(l.id) as with_vat
          from public.purchase_documents b
          join public.purchase_lines l on l.purchase_id = b.id and l.net_cents is null
         where b.id = d.id or (b.original_document_id = d.id and b.kind = 'credit_note' and b.state = 'approved')) n
     where public.feature_effective(p_workspace_id, 'purchases') and o.workspace_id = p_workspace_id and o.project_id is not null
       and coalesce(d.original_date, d.received_on) between v_first and v_last
       and not exists (select from public.project_entries x where x.workspace_id = p_workspace_id and x.bill = d.id)
  ), part as (
    select project, case when upper(currency) = v_money then net end as sales, 0::numeric as cost, 0::bigint as with_vat,
           case when upper(currency) = v_money then 0 else 1 end as other
      from document where day between v_first and v_last
    union all
    select project, 0, net, case when net is null then 0 else with_vat end, case when net is null then 1 else 0 end from bill
    union all
    -- rounded once for each entry, as on the page of the project
    select x.project, 0, round((case when x.kind = 'Time' then round(x.minutes / 60.0, 6) else coalesce(x.quantity, 1) end)
             * x.cost_net * v_minor), (x.cost is not null)::int, 0
      from public.project_entries x
     where x.workspace_id = p_workspace_id and x.kind in ('Time', 'Sale', 'Purchase') and x.review is null
       and (x.cost is not null or x.cost_net is not null)
       and x.day between v_first and least(v_last, public.workspace_today(p_workspace_id))
  ), summed as (
    select project, coalesce(sum(sales), 0)::bigint as sales, coalesce(sum(cost), 0)::bigint as cost,
           sum(with_vat)::bigint as with_vat, sum(other)::bigint as other
      from part group by project
  )
  select jsonb_build_object('sales_minor', coalesce(sum(s.sales), 0)::text, 'cost_minor', coalesce(sum(s.cost), 0)::text,
           'margin_minor', case when coalesce(sum(s.with_vat), 0) = 0 then coalesce(sum(s.sales - s.cost), 0)::text end),
         coalesce(jsonb_agg(jsonb_build_object('project_id', s.project, 'title', p.title, 'sales_minor', s.sales::text,
           'cost_minor', s.cost::text, 'margin_minor', case when s.with_vat = 0 then (s.sales - s.cost)::text end,
           'costs_with_vat', s.with_vat, 'other_currency', s.other) order by s.sales - s.cost desc, p.title, s.project), '[]'),
         coalesce(sum(s.with_vat), 0), coalesce(sum(s.other), 0)
    into v_total, v_projects, v_with_vat, v_other
    from summed s join public.freelance_projects p on p.id = s.project;
  return jsonb_build_object('kpi', 'projects.margin') || (v_scope - array['first_day', 'over']) || v_total
    || jsonb_build_object('projects', v_projects, 'costs_with_vat', v_with_vat, 'other_currency', v_other,
      'quality', to_jsonb(array_remove(array[case when v_other > 0 or not (v_scope ->> 'over')::boolean then 'partial' end,
                                             case when v_with_vat > 0 then 'unavailable' end], null)),
      'reasons', to_jsonb(array_remove(array[case when v_with_vat > 0 then 'costs_with_vat' end,
                                             case when v_other > 0 then 'other_currency' end,
                                             case when not (v_scope ->> 'over')::boolean then 'period_not_over' end], null)),
      'computed_at', now());
end
$$;
revoke execute on function public.kpi_project_margin(uuid, text, text) from public, anon;
grant execute on function public.kpi_project_margin(uuid, text, text) to authenticated;
comment on function public.kpi_project_margin(uuid, text, text) is
  'What all projects sold less what they cost, before VAT, in whole months: in all and by project.';

-- ── the batch ───────────────────────────────────────────────────────────────────────────────────────────
do $do$
declare
  v_def text := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
begin
  -- The two figures beside the others. Patched and not restated: an installed app knows the refusal of a batch by its code
  -- 42501, which a restated body may no longer raise.
  v_def := pg_temp.anchor_replace(v_def, $o$"stock.below_minimum": "kpi_stock_below_minimum"$o$, $n$"stock.below_minimum": "kpi_stock_below_minimum",
    "projects.hours": "kpi_project_hours",
    "projects.margin": "kpi_project_margin"$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');$o$,
    $n$v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_project_hours' then
          v_res := public.kpi_project_hours(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_project_margin' then
          v_res := public.kpi_project_margin(p_workspace_id, r ->> 'from_month', r ->> 'to_month');$n$);
  if v_def is null then raise exception 'bi_query_batch_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$do$;

select public.set_deskilo_schema_version(1443);
