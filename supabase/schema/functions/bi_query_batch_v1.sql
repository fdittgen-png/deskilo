-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_query_batch_v1(p_workspace_id uuid, p_requests jsonb)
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
    "stock.below_minimum": "kpi_stock_below_minimum",
    "projects.hours": "kpi_project_hours",
    "projects.margin": "kpi_project_margin",
    "sessions.fill_rate": "kpi_sessions",
    "sessions.attendance": "kpi_sessions",
    "sessions.no_shows": "kpi_sessions",
    "sessions.late_cancellations": "kpi_sessions",
    "sessions.waiting_length": "kpi_sessions",
    "sessions.sales_invoiced": "kpi_session_sales",
    "sessions.sales_received": "kpi_session_sales",
    "sessions.value": "kpi_session_sales"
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
    if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, v_metric)
       or (public.has_permission(p_workspace_id, 'viewPersonalData') is not true
           and exists (select 1 from jsonb_array_elements(p_requests) e
                        where e ->> 'metric_id' = v_metric and e ->> 'function' in ('kpi_sessions', 'kpi_session_sales')
                          and 'practitioner' in (coalesce(e ->> 'cut', ''), coalesce(e ->> 'filter_by', '')))) then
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
      -- #2578 -- the time bound: once the batch has computed for its budget,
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
        when 'kpi_project_hours' then
          v_res := public.kpi_project_hours(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_project_margin' then
          v_res := public.kpi_project_margin(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_session_sales' then
          v_res := public.kpi_session_sales(
            p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz, nullif(r ->> 'cut', ''),
            nullif(r ->> 'filter_by', ''), nullif(r ->> 'filter_value', ''));
        when 'kpi_sessions' then
          v_res := public.kpi_sessions(
            p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz, nullif(r ->> 'cut', ''),
            nullif(r ->> 'filter_by', ''), nullif(r ->> 'filter_value', ''));
      end case;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object('ok', true, 'result', v_res));
    exception when others then
      -- The reader's own refusal refuses the batch: no quiet gaps.
      if sqlstate = '42501' then raise; end if;
      v_out := v_out || jsonb_build_array(v_meta || jsonb_build_object(
        'ok', false, 'code', sqlstate, 'message', left(sqlerrm, 200)));
    end;
  end loop;
  return jsonb_build_object('computed_at', public.business_now(p_workspace_id), 'results', v_out);
end;
$function$
