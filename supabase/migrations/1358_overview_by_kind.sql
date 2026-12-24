-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the registry and the batch restated with six more figures, two functions patched, nine new ones; nothing stored
--  changes. An app of the last release asks for none of the six and reads every other answer as before)
--
-- The figures the Overview puts first for a kind of business, each the number its own list shows.
--
--   * sales.open_receivables: what customers owe on every open invoice, due or not.
--   * sales.counter_today: the sales of the counter on today's date of the business.
--   * sales.open_quotes: the quotes sent, still valid and not yet answered.
--   * purchases.open_payables: what the business still owes, to suppliers and to its own people.
--   * sessions.appointments_ahead: the appointments of today and the days after it.
--   * stock.below_minimum: the goods at or under the level at which they are ordered again.
--   * finance.invoiced is answered while the business invoices.
-- An amount is in minor units with its currency; several currencies are several amounts and never a sum.
-- Refusals: 42501 for a reader without the right and for an assistant's token, DKN01 while the function is off.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the registry ────────────────────────────────────────────────────────────────────────────────────────
-- restates 1357: six more figures
create or replace function public.kpi_registry()
returns jsonb language sql immutable set search_path = public as $$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":2,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sessions.places_booked_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"sessions.passes_ending":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","manageServices"]},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.counter_today":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_quotes":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.open_payables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sessions.appointments_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"stock.below_minimum":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewStock"]}}'::jsonb;
$$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

-- ── what the six have in common ─────────────────────────────────────────────────────────────────────────
-- Who is asking is judged before this, by kpi_overview_scope, so a stranger learns nothing here.
create or replace function public.require_overview_functions(p_workspace_id uuid, p_functions text[])
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from unnest(p_functions) f where public.feature_effective(p_workspace_id, f) is not true) then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'this function is off for this workspace');
  end if;
end
$$;
comment on function public.require_overview_functions(uuid, text[]) is
  'Refuses a figure of the Overview while a function it counts is off for the business.';
revoke execute on function public.require_overview_functions(uuid, text[]) from public, anon, authenticated;

create or replace function public.overview_count_figure(p_kpi text, p_from text, p_to text, p_scope jsonb, p_count bigint)
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object(
    'kpi', p_kpi, 'version', 1, 'from', p_from, 'to', p_to, 'value', p_count, 'count', p_count, 'currency', '',
    'quality', case when (p_scope ->> 'current')::boolean then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when (p_scope ->> 'current')::boolean then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', now())
$$;
comment on function public.overview_count_figure(text, text, text, jsonb, bigint) is
  'The answer of a figure of the Overview that counts things of today.';
revoke execute on function public.overview_count_figure(text, text, text, jsonb, bigint) from public, anon, authenticated;

-- p_rows holds one object per currency: currency, amount_minor and count. With one currency, or none, there is one
-- value; with several the value is null and the amounts stand beside each other in "amounts".
create or replace function public.overview_money_figure(p_kpi text, p_from text, p_to text, p_scope jsonb, p_rows jsonb)
returns jsonb language sql stable set search_path = public as $$
  select public.overview_count_figure(p_kpi, p_from, p_to, p_scope, a.n) || jsonb_build_object(
    'currency', case when a.currencies = 1 then a.only_currency else p_scope ->> 'currency' end,
    'value', case when a.currencies <= 1 then a.amount::text end,
    'amounts', a.amounts)
    || case when a.currencies <= 1 then '{}'::jsonb else jsonb_build_object(
         'quality', '["unavailable"]'::jsonb, 'reasons', '["several_currencies"]'::jsonb) end
    from (select count(*) as currencies, min(r ->> 'currency') as only_currency,
                 coalesce(sum((r ->> 'amount_minor')::bigint), 0) as amount,
                 coalesce(sum((r ->> 'count')::bigint), 0)::bigint as n,
                 coalesce(jsonb_agg(r order by r ->> 'currency'), '[]'::jsonb) as amounts
            from jsonb_array_elements(coalesce(p_rows, '[]'::jsonb)) r) a
$$;
comment on function public.overview_money_figure(text, text, text, jsonb, jsonb) is
  'The answer of a figure of the Overview that is an amount of today, one amount per currency.';
revoke execute on function public.overview_money_figure(text, text, text, jsonb, jsonb) from public, anon, authenticated;

-- ── the six figures ─────────────────────────────────────────────────────────────────────────────────────
create or replace function public.kpi_open_receivables(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.open_receivables', p_from, p_to);
begin
  perform public.require_overview_functions(p_workspace_id, array['invoicing']);
  return public.overview_money_figure('sales.open_receivables', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      -- The sum of the customers' page (still due, and what waits for a confirmation), without the rest that page asks
      -- of every invoice for its lists: one question less for each of some thousand invoices.
      from (with o as materialized (
                    select i.currency, public.invoice_still_due_cents(i.id) as still_due,
                           coalesce(p.pending, 0) + case when m.status = 'pending' and not coalesce(p.of_match, false)
                                                         then coalesce(m.paid_cents, 0) else 0 end as awaiting
                      from public.invoices i
                      left join lateral (select x.status, x.paid_cents, x.event_id from public.invoice_matches x
                                          where x.invoice_id = i.id order by x.matched_at desc limit 1) m on true
                      left join lateral (select sum(y.amount_cents) filter (where e.status = 'pending') as pending,
                                                bool_or(y.event_id = m.event_id) as of_match
                                           from public.invoice_match_payments y join public.events e on e.id = y.event_id
                                          where y.invoice_id = i.id) p on true
                     where i.workspace_id = p_workspace_id and i.voided_at is null
                       and i.settled_by_invoice_id is null and i.total_cents >= 0)
            select o.currency, sum(o.still_due + o.awaiting) as amount, count(*) as n
              from o where o.still_due > 0 or o.awaiting > 0 group by o.currency) t));
end
$$;
comment on function public.kpi_open_receivables(uuid, text, text) is
  'What customers owe today on every open invoice, due or not, one amount per currency; what is to be paid back is none of it.';
revoke execute on function public.kpi_open_receivables(uuid, text, text) from public, anon;
grant execute on function public.kpi_open_receivables(uuid, text, text) to authenticated;

create or replace function public.kpi_counter_today(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.counter_today', p_from, p_to);
  v_today date := public.workspace_today(p_workspace_id);
begin
  perform public.require_overview_functions(p_workspace_id, array['counterReceipts']);
  return public.overview_money_figure('sales.counter_today', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      -- the sales as the day's report of the till adds them; a correction stands in that report on its own
      from (select r.currency, sum(r.total_minor) as amount, count(*) as n
              from public.workspaces w
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
              join public.counter_receipts r on r.workspace_id = w.id
             where w.id = p_workspace_id and r.state = 'finalized' and r.kind = 'sale'
               and r.finalized_at >= v_today::timestamp at time zone z.tz
               and r.finalized_at < (v_today + 1)::timestamp at time zone z.tz
             group by r.currency) t));
end
$$;
comment on function public.kpi_counter_today(uuid, text, text) is
  'The sales of the counter on today''s date of the business, one amount per currency.';
revoke execute on function public.kpi_counter_today(uuid, text, text) from public, anon;
grant execute on function public.kpi_counter_today(uuid, text, text) to authenticated;

create or replace function public.kpi_open_quotes(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.open_quotes', p_from, p_to);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['customerQuotes']);
  select count(*) into v_count from public.customer_quotes q
   where q.workspace_id = p_workspace_id and q.status = 'sent'
     -- the same rule as the mark "expired" of the quotes' page
     and exists (select 1 from public.customer_quote_revisions r
                  where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
                    and r.valid_until >= public.workspace_today(p_workspace_id));
  return public.overview_count_figure('sales.open_quotes', p_from, p_to, v_scope, v_count);
end
$$;
comment on function public.kpi_open_quotes(uuid, text, text) is
  'How many quotes are sent, still valid and not yet answered.';
revoke execute on function public.kpi_open_quotes(uuid, text, text) from public, anon;
grant execute on function public.kpi_open_quotes(uuid, text, text) to authenticated;

create or replace function public.kpi_open_payables(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'purchases.open_payables', p_from, p_to);
begin
  perform public.require_overview_functions(p_workspace_id, array['purchases']);
  return public.overview_money_figure('purchases.open_payables', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      from (select o.currency, sum(o.remaining) as amount, count(*) as n
              from (select ob.currency, ob.amount_cents - coalesce(p.paid, 0) as remaining
                      from public.purchase_obligations ob
                      left join lateral (select sum(a.amount_cents) as paid
                                           from public.purchase_settlement_allocations a
                                          where a.workspace_id = ob.workspace_id and a.obligation_id = ob.id) p on true
                     where ob.workspace_id = p_workspace_id and ob.state <> 'cancelled'
                       -- what an invoice of the person took off is settled, as on the page of the purchases
                       and public.purchase_obligation_invoice(ob) is null) o
             where o.remaining > 0 group by o.currency) t));
end
$$;
comment on function public.kpi_open_payables(uuid, text, text) is
  'What the business still owes on its purchases, to suppliers and to its own people, one amount per currency.';
revoke execute on function public.kpi_open_payables(uuid, text, text) from public, anon;
grant execute on function public.kpi_open_payables(uuid, text, text) to authenticated;

create or replace function public.kpi_appointments_ahead(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.appointments_ahead', p_from, p_to);
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
  v_today date := public.workspace_today(p_workspace_id);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['sessions', 'sessionAppointments']);
  select count(*) into v_count
    from public.workspaces w
   cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
    join public.sessions s on s.workspace_id = w.id
   where w.id = p_workspace_id and s.origin = 'appointment' and s.state = 'scheduled'
     and s.starts_at >= v_today::timestamp at time zone z.tz
     and s.starts_at < (v_today + v_days)::timestamp at time zone z.tz;
  return public.overview_count_figure('sessions.appointments_ahead', p_from, p_to, v_scope, v_count)
      || jsonb_build_object('days', v_days);
end
$$;
comment on function public.kpi_appointments_ahead(uuid, text, text) is
  'The appointments that take place today and on the days after it, by the business''s calendar.';
revoke execute on function public.kpi_appointments_ahead(uuid, text, text) from public, anon;
grant execute on function public.kpi_appointments_ahead(uuid, text, text) to authenticated;

create or replace function public.kpi_stock_below_minimum(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'stock.below_minimum', p_from, p_to);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['stockManagement', 'stockReorder']);
  -- the rows of the page of what is low: one per item and site
  select count(*) into v_count from public.stock_low_rows(p_workspace_id, null);
  return public.overview_count_figure('stock.below_minimum', p_from, p_to, v_scope, v_count);
end
$$;
comment on function public.kpi_stock_below_minimum(uuid, text, text) is
  'How many goods are at or under the level at which they are ordered again.';
revoke execute on function public.kpi_stock_below_minimum(uuid, text, text) from public, anon;
grant execute on function public.kpi_stock_below_minimum(uuid, text, text) to authenticated;

-- ── what is low, counted once per point ─────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_low_rows(uuid, uuid)'::regprocedure);
begin
  -- The quantity at hand is read in several places of the answer: it is counted once per point and kept.
  v_def := pg_temp.anchor_replace(v_def, '), held as (', '), held as materialized (');
  if v_def is null then raise exception 'stock_low_rows is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the month's invoices while the business invoices ────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_finance_summary(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  if not public.feature_effective(p_workspace_id, 'workspaceStatus') then$o$,
    $n$  if not (public.feature_effective(p_workspace_id, 'workspaceStatus')
          or public.feature_effective(p_workspace_id, 'invoicing')) then$n$);
  if v_def is null then raise exception 'kpi_finance_summary is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the batch ───────────────────────────────────────────────────────────────────────────────────────────
-- restates 1357: the six figures beside the others
create or replace function public.bi_query_batch_v1(p_workspace_id uuid, p_requests jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- The function behind every metric that comes as part of a function's whole answer over whole months. Such a
  -- request names the function too: an app that does not name it cannot read the answer, and is told the metric is
  -- unsupported, as before.
  c_windowed constant jsonb := '{
    "purchases.ap_outstanding": "kpi_purchases_summary",
    "purchases.member_reimbursements_due": "kpi_purchases_summary",
    "purchases.pending_reviews": "kpi_purchases_summary",
    "cash.recorded_outflows": "kpi_purchases_summary",
    "purchases.operating_costs": "kpi_costs_summary",
    "assets.acquisitions": "kpi_costs_summary",
    "finance.recorded_contribution": "kpi_costs_summary",
    "assets.book_depreciation": "kpi_costs_summary",
    "finance.contribution_after_depreciation": "kpi_costs_summary",
    "purchases.unbilled_commitments": "kpi_costs_summary",
    "purchases.forecast_outflows": "kpi_costs_summary",
    "finance.cost_allocation": "kpi_cost_allocation",
    "people.active_memberships_current": "kpi_memberships_current",
    "sales.overdue_receivables": "kpi_overdue_receivables",
    "operations.pending_actions_current": "kpi_pending_actions_current",
    "customers.payment_behaviour": "kpi_customer_quality",
    "customers.dunning_load": "kpi_customer_quality",
    "customers.credit_and_writeoff": "kpi_customer_quality",
    "customers.concentration": "kpi_customer_quality",
    "vendors.spend": "kpi_vendor_quality",
    "vendors.category_spend": "kpi_vendor_quality",
    "vendors.payment_punctuality": "kpi_vendor_quality",
    "vendors.billing_lag": "kpi_vendor_quality",
    "vendors.delivery": "kpi_vendor_quality",
    "sales.revenue_by_kind": "kpi_sales_quality",
    "sales.revenue_by_service": "kpi_sales_quality",
    "sales.room_margin": "kpi_sales_quality",
    "items.unit_prices": "kpi_item_margins",
    "items.product_margin": "kpi_item_margins",
    "items.vendor_margin": "kpi_item_margins",
    "cash.bank_inflows": "kpi_bank_movements",
    "cash.bank_outflows": "kpi_bank_movements",
    "cash.bank_unallocated": "kpi_bank_movements",
    "sessions.places_booked_ahead": "kpi_class_places",
    "sessions.passes_ending": "kpi_passes_ending",
    "sales.open_receivables": "kpi_open_receivables",
    "sales.counter_today": "kpi_counter_today",
    "sales.open_quotes": "kpi_open_quotes",
    "purchases.open_payables": "kpi_open_payables",
    "sessions.appointments_ahead": "kpi_appointments_ahead",
    "stock.below_minimum": "kpi_stock_below_minimum"
  }';
  r jsonb;
  v_out jsonb := '[]'::jsonb;
  v_res jsonb;
  v_metric text;
  v_function text;
  v_def jsonb;
  v_meta jsonb;
  v_started timestamptz := clock_timestamp();
  v_budget interval;
  v_people_only boolean;
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if p_requests is null or jsonb_typeof(p_requests) <> 'array'
     or jsonb_array_length(p_requests) not between 1 and public.bi_batch_limit(p_workspace_id) then
    raise exception 'a batch has between 1 and % requests', public.bi_batch_limit(p_workspace_id)
      using errcode = '22023';
  end if;
  -- The caller's rights come first, for every metric the batch names: a
  -- refusal never depends on how far the time budget got.
  for v_metric in
    select distinct e ->> 'metric_id'
      from jsonb_array_elements(p_requests) e
     where e ->> 'metric_id' in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
        or c_windowed ->> (e ->> 'metric_id') = e ->> 'function'
  loop
    if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, v_metric) then
      raise exception 'not allowed to read the % figures of this workspace', v_metric
        using errcode = '42501';
    end if;
  end loop;
  -- Read after the batch's own checks, so they answer first.
  v_budget := make_interval(secs => public.bi_batch_time_budget_ms(p_workspace_id) / 1000.0);
  for r in select * from jsonb_array_elements(p_requests) loop
    v_metric := r ->> 'metric_id';
    -- Only the metrics this batch answers; their descriptor is the registry's.
    v_function := case when v_metric = 'capacity.seat_utilisation' then 'kpi_seat_capacity'
                       when v_metric in ('finance.invoiced', 'finance.collected') then 'kpi_finance_summary'
                       when c_windowed ->> v_metric = r ->> 'function' then r ->> 'function' end;
    v_def := case when v_function is not null then public.kpi_registry() -> v_metric end;
    v_meta := jsonb_build_object('request_key', r ->> 'request_key', 'metric_id', v_metric)
      || case when v_def is null then '{}'::jsonb
              else jsonb_build_object('metric_version', v_def -> 'version', 'unit', v_def -> 'unit',
                                      'date_basis', v_def -> 'date_basis', 'coverage', v_def -> 'coverage') end;
    begin
      -- the time bound: once the batch has computed for its budget,
      -- the figures not reached yet are answered as over budget (54000; a
      -- handler never catches 57014), each named, so the page shows what it has
      -- and never waits for the server's request timeout to drop the read.
      if clock_timestamp() - v_started > v_budget then
        raise exception 'over the batch time budget' using errcode = '54000';
      end if;
      if v_def is null then
        raise exception 'unsupported metric' using errcode = '0A000';
      end if;
      v_people_only := v_function = 'kpi_memberships_current' and coalesce(r -> 'metric_version' = '1'::jsonb, false);
      if v_people_only then
        v_meta := v_meta || '{"metric_version": 1}'::jsonb;
      elsif r ? 'metric_version' and r -> 'metric_version' <> v_def -> 'version' then
        raise exception 'this metric is at another version here' using errcode = '0A000';
      end if;
      -- Each function checks its own rights again, on its own metrics: the batch never answers more than it does.
      case v_function
        when 'kpi_seat_capacity' then
          v_res := public.kpi_seat_capacity(
            p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz,
            nullif(r ->> 'level_id', '')::uuid);
        when 'kpi_finance_summary' then
          v_res := public.kpi_finance_summary(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_purchases_summary' then
          v_res := public.kpi_purchases_summary(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_costs_summary' then
          v_res := public.kpi_costs_summary(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_cost_allocation' then
          v_res := public.kpi_cost_allocation(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_memberships_current' then
          v_res := public.kpi_memberships_current(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
          if v_people_only then
            v_res := (v_res - 'people') || (select jsonb_build_object('version', 1, 'value', count(*), 'count', count(*))
              from public.members m where m.workspace_id = p_workspace_id and m.status = 'active');
          end if;
        when 'kpi_overdue_receivables' then
          v_res := public.kpi_overdue_receivables(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_pending_actions_current' then
          v_res := public.kpi_pending_actions_current(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_customer_quality' then
          v_res := public.kpi_customer_quality(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_vendor_quality' then
          v_res := public.kpi_vendor_quality(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_sales_quality' then
          v_res := public.kpi_sales_quality(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_item_margins' then
          v_res := public.kpi_item_margins(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_bank_movements' then
          v_res := public.kpi_bank_movements(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_class_places' then
          v_res := public.kpi_class_places(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_passes_ending' then
          v_res := public.kpi_passes_ending(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_open_receivables' then
          v_res := public.kpi_open_receivables(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_counter_today' then
          v_res := public.kpi_counter_today(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_open_quotes' then
          v_res := public.kpi_open_quotes(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_open_payables' then
          v_res := public.kpi_open_payables(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_appointments_ahead' then
          v_res := public.kpi_appointments_ahead(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_stock_below_minimum' then
          v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
      end case;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object('ok', true, 'result', v_res));
    exception when others then
      -- The reader's own refusal refuses the batch: no quiet gaps.
      if sqlstate = '42501' then raise; end if;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object(
        'ok', false, 'code', sqlstate, 'message', left(sqlerrm, 200)));
    end;
  end loop;
  return jsonb_build_object('computed_at', now(), 'results', v_out);
end;
$function$;
revoke execute on function public.bi_query_batch_v1(uuid, jsonb) from public, anon;
grant execute on function public.bi_query_batch_v1(uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1358);
