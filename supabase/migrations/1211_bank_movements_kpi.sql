-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new reader and three new keys of the KPI registry; an app of the last release does not call the reader and
--  does not know the keys, so it reads every figure it read before exactly as before)
--
-- #5206 PR 1 -- what entered and left each bank account, and how much of it is still unexplained, by the bank's
-- booking day: kpi_bank_movements(p_workspace_id, p_from, p_to), whole months YYYY-MM, at most 24.
--
-- It reads the imported statement lines (bank_statement_lines) whose booking day falls in the months, per account
-- and currency, and classifies each line by where it stands (bank_line_status, unchanged: the classification lives
-- there and nowhere else):
--   duplicate                 no movement: left out of every amount and of the count of lines;
--   open, review              unexplained: money in for its amount, money out for what is left of it once its
--                             payments are deducted (bank_line_left_cents), so a debit partly mapped counts the rest;
--   recorded                  a customer's payment recorded from the line, its invoice still to name: counted, and
--                             reported apart (recorded_in_minor);
--   set_aside                 set aside with a kind: counted, and reported apart (set_aside_in/out_minor);
--   matched, pending, reconciled, payout   explained.
-- Every account whose statements reach into the months answers in its own currency with the first and last day its statements cover and whether they cover
-- every day of the months; two accounts or two currencies are never added, so there is no total across them. The
-- months of one account are summed (accounts), and each month of each account is answered too (months). A transfer
-- between two own accounts is in both of them until such transfers are paired.
--
-- Rights: the bank's reader (bank_import_actor(ws, 'read'): an active member, not an assistant's token, with
-- bankImport on, who may read the statements) and the figures' rights (kpi_readable of cash.bank_inflows).
-- Refusals: 42501 (a stranger, an assistant's token, a member who may not read the statements: the bank's actor
-- check), DKO08 {"reason": "not_allowed"} (a reader of the statements without the figures' rights), 0A000
-- (bankImport off), DKB02 {"reason": "months"} (months that are not months, from after to, more than 24 months).
--
-- The registry restated whole with the three figures (kpi_registry_sql_test holds it equal to the Dart catalogue).

-- restates 0699
create or replace function public.kpi_registry()
returns jsonb
language sql immutable set search_path = public as $registry$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]}}'::jsonb;
$registry$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

create or replace function public.kpi_bank_movements(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_accounts jsonb; v_months jsonb; v_partial boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  if not public.kpi_readable(p_workspace_id, 'cash.bank_inflows') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'you may not read the bank figures');
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + make_interval(months => 23) then
    perform public.refuse('DKB02', '{"reason": "months"}'::jsonb,
      'the months must be YYYY-MM, from <= to, at most 24 months');
  end if;

  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date - 1;

  with cover as (
    select s.account, s.currency, min(s.period_from) as first_day, max(s.period_to) as last_day,
           bool_or(s.period_to >= v_start and s.period_from <= v_cut) as touches
      from public.bank_statements s
     where s.workspace_id = p_workspace_id
     group by 1, 2
  ), covered as (
    -- every day of the months lies in a statement of the account
    select c.*, not exists (
             select 1 from generate_series(v_start, v_cut, make_interval(days => 1)) d(day)
              where not exists (select 1 from public.bank_statements s
                                 where s.workspace_id = p_workspace_id and s.account = c.account
                                   and s.currency = c.currency
                                   and d.day::date between s.period_from and s.period_to)) as covers
      from cover c
  ), lines as (
    select l.account, l.currency, to_char(l.booking_date, 'YYYY-MM') as month, l.amount_cents::bigint as amount,
           public.bank_line_status(l) as status,
           case when l.amount_cents < 0 then public.bank_line_left_cents(l) else l.amount_cents::bigint end as left_cents
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.booking_date between v_start and v_cut
  ), per_month as (
    select x.account, x.currency, x.month,
           coalesce(sum(x.amount) filter (where x.amount > 0), 0) as in_c,
           coalesce(-sum(x.amount) filter (where x.amount < 0), 0) as out_c,
           coalesce(sum(x.left_cents) filter (where x.amount > 0 and x.status in ('open', 'review')), 0) as un_in,
           coalesce(sum(x.left_cents) filter (where x.amount < 0 and x.status in ('open', 'review')), 0) as un_out,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'recorded'), 0) as rec_in,
           coalesce(sum(x.amount) filter (where x.amount > 0 and x.status = 'set_aside'), 0) as sa_in,
           coalesce(-sum(x.amount) filter (where x.amount < 0 and x.status = 'set_aside'), 0) as sa_out,
           count(*) as n
      from lines x
     where x.status <> 'duplicate'
     group by 1, 2, 3
  ), per_account as (
    select m.account, m.currency, sum(m.in_c) as in_c, sum(m.out_c) as out_c, sum(m.un_in) as un_in,
           sum(m.un_out) as un_out, sum(m.rec_in) as rec_in, sum(m.sa_in) as sa_in, sum(m.sa_out) as sa_out,
           sum(m.n) as n
      from per_month m
     group by 1, 2
  ), accounts as (
    select coalesce(c.account, a.account) as account, coalesce(c.currency, a.currency) as currency,
           c.first_day, c.last_day, coalesce(c.covers, false) as covers,
           coalesce(a.in_c, 0) as in_c, coalesce(a.out_c, 0) as out_c, coalesce(a.un_in, 0) as un_in,
           coalesce(a.un_out, 0) as un_out, coalesce(a.rec_in, 0) as rec_in, coalesce(a.sa_in, 0) as sa_in,
           coalesce(a.sa_out, 0) as sa_out, coalesce(a.n, 0) as n
      from covered c
      full join per_account a on a.account = c.account and a.currency = c.currency
     -- an account none of whose statements reaches into the months is not part of the answer
     where coalesce(c.touches, false) or a.account is not null
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'account', a.account, 'currency', a.currency, 'first_day', a.first_day, 'last_day', a.last_day,
           'covers_period', a.covers,
           'in_minor', a.in_c::text, 'out_minor', a.out_c::text,
           'unexplained_in_minor', a.un_in::text, 'unexplained_out_minor', a.un_out::text,
           'recorded_in_minor', a.rec_in::text,
           'set_aside_in_minor', a.sa_in::text, 'set_aside_out_minor', a.sa_out::text,
           'lines', a.n) order by a.account, a.currency), '[]'::jsonb),
         coalesce(bool_or(not a.covers), false),
         (select coalesce(jsonb_agg(jsonb_build_object(
                   'month', m.month, 'account', m.account, 'currency', m.currency,
                   'in_minor', m.in_c::text, 'out_minor', m.out_c::text,
                   'unexplained_in_minor', m.un_in::text, 'unexplained_out_minor', m.un_out::text,
                   'recorded_in_minor', m.rec_in::text,
                   'set_aside_in_minor', m.sa_in::text, 'set_aside_out_minor', m.sa_out::text,
                   'lines', m.n) order by m.month, m.account, m.currency), '[]'::jsonb)
            from per_month m)
    into v_accounts, v_partial, v_months
    from accounts a;

  if jsonb_array_length(v_accounts) = 0 then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'no_statements'::text;
  elsif v_partial then
    v_reasons := v_reasons || 'coverage_partial'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'cash.bank_movements', 'version', 1,
    'from', p_from, 'to', p_to, 'cutoff', v_cut,
    'accounts', v_accounts,
    'months', v_months,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$fn$;
revoke execute on function public.kpi_bank_movements(uuid, text, text) from public, anon;
grant execute on function public.kpi_bank_movements(uuid, text, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1211);
