-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the registry restated with six more figures, three functions patched, nine new ones; nothing stored changes.
-- An app of the last release asks for none of the six and reads every other answer as before)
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
-- restates 1358: six more figures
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
do $patch$
declare
  v_def text := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
begin
  -- The six figures beside the others. Patched and not restated: an installed app knows the refusal of a batch by its
  -- code 42501, which a restated body may no longer raise.
  v_def := pg_temp.anchor_replace(v_def, $o$"sessions.passes_ending": "kpi_passes_ending"$o$, $n$"sessions.passes_ending": "kpi_passes_ending",
    "sales.open_receivables": "kpi_open_receivables",
    "sales.counter_today": "kpi_counter_today",
    "sales.open_quotes": "kpi_open_quotes",
    "purchases.open_payables": "kpi_open_payables",
    "sessions.appointments_ahead": "kpi_appointments_ahead",
    "stock.below_minimum": "kpi_stock_below_minimum"$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_res := public.kpi_passes_ending(p_workspace_id, r ->> 'from_month', r ->> 'to_month');$o$,
    $n$v_res := public.kpi_passes_ending(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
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
          v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');$n$);
  if v_def is null then raise exception 'bi_query_batch_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1361);
