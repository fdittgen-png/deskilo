-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one function patched, its signature and its answers kept; it answers more requests than before)
--
-- The Overview reads each figure's evolution in one call instead of one call a month. bi_query_batch_v1 answered seat
-- use and the two finance figures only; it now answers the eleven other figure functions as well, each with its own
-- arguments, on the snapshot of one call.
--   * Rights stay first: every metric a batch names is checked before the first figure is computed, and the function
--     behind it checks its own rights again.
--   * The time budget and the limit stay. The batch answers in the order it was asked, so a caller that asks the
--     newest period first loses the oldest ones when the time is spent, each as a named gap.
--   * A request for one of the eleven names the function whose whole answer it can read. Without that name the metric
--     is unsupported (0A000), as before: an app of the last release exports reports through this same function, and
--     it reads every answer that is not seat use as a finance summary.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
begin
  -- the function behind each metric
  v_def := pg_temp.anchor_replace(v_def, $o$  r jsonb;
  v_out jsonb$o$, $n$  -- The function behind every metric that comes as part of a function's whole answer over whole months. Such a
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
    "cash.bank_unallocated": "kpi_bank_movements"
  }';
  r jsonb;
  v_out jsonb$n$);
  -- the function a request is answered by
  v_def := pg_temp.anchor_replace(v_def, $o$  v_metric text;
$o$, $n$  v_metric text;
  v_function text;
$n$);
  -- the rights of every metric named
  v_def := pg_temp.anchor_replace(v_def, $o$where e ->> 'metric_id' in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
$o$, $n$where e ->> 'metric_id' in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
        or c_windowed ->> (e ->> 'metric_id') = e ->> 'function'
$n$);
  -- the descriptor
  v_def := pg_temp.anchor_replace(v_def, $o$    v_def := case when v_metric in ('capacity.seat_utilisation', 'finance.invoiced', 'finance.collected')
                  then public.kpi_registry() -> v_metric end;
$o$, $n$    v_function := case when v_metric = 'capacity.seat_utilisation' then 'kpi_seat_capacity'
                       when v_metric in ('finance.invoiced', 'finance.collected') then 'kpi_finance_summary'
                       when c_windowed ->> v_metric = r ->> 'function' then r ->> 'function' end;
    v_def := case when v_function is not null then public.kpi_registry() -> v_metric end;
$n$);
  -- the call
  v_def := pg_temp.anchor_replace(v_def, $o$      if v_metric = 'capacity.seat_utilisation' then
        v_res := public.kpi_seat_capacity(
          p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz,
          nullif(r ->> 'level_id', '')::uuid);
      else
        v_res := public.kpi_finance_summary(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
      end if;
$o$, $n$      -- Each function checks its own rights again, on its own metrics: the batch never answers more than it does.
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
      end case;
$n$);
  if v_def is null then raise exception '1269: a bi_query_batch_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

select public.set_deskilo_schema_version(1269);
