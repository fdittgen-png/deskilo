-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- What a page shows or counts as the day of a row: created_datetime is evidence and holds the real moment, so for a test business on a
-- chosen date it is the wrong day. Such a row now also says when it happened by the date of its business. For a business in real time
-- that column stays empty and created_datetime answers as before: no figure of it can change, and no row of today is touched.

-- ── 1. when a row happened by the date of its business ───────────────────────────────────────────────────────────────
create function public.business_moment_stamp() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  -- a moment that comes along, as with the rows of a business that moves here, stays
  if new.happened_at is null and v_moment <> now() then new.happened_at := v_moment; end if; -- real time: the column stays empty
  return new;
end
$function$;
revoke execute on function public.business_moment_stamp() from public, anon, authenticated;
comment on function public.business_moment_stamp() is 'Says in a new row of a test business on a chosen date when it happened by that date; without a chosen date it leaves the row alone.';

do $columns$
declare t text;
begin
  foreach t in array array['bank_line_closures', 'bank_line_payment_reversals', 'bank_line_payments', 'bank_line_unmatches', 'counter_cash_entries', 'counter_day_closes', 'counter_receipt_copies',
    'counter_refunds', 'counter_tills', 'customer_order_revisions', 'customer_orders', 'item_group_history', 'purchase_documents', 'purchase_orders', 'purchase_settlement_allocations',
    'purchase_sources', 'purchase_supplier_credits', 'remote_orders', 'stock_counts', 'stock_lots'] loop
    execute format('alter table public.%I add column happened_at timestamptz', t);
    execute format('comment on column public.%I.happened_at is %L', t, 'When it happened by the chosen date of a test business. Empty in real time: then created_datetime says it.');
    -- before the other triggers of its table, which run in the order of their names, and after the one that fills in a listed column
    execute format('create trigger a0_business_time_row before insert on public.%I for each row when (coalesce(current_setting(''deskilo.clock'', true), '''') <> ''-'') execute function public.business_moment_stamp()', t);
  end loop;
end
$columns$;

-- ── 2. who shows or counts that day ──────────────────────────────────────────────────────────────────────────────────
-- Puts the day of the business where a function read the real moment of the row p_alias. The number of places is part of the line: a
-- function that somebody changed meanwhile stops here instead of being changed in half.
create or replace function pg_temp.happened(p_function text, p_alias text, p_places integer, p_column text default null) returns void language plpgsql as $fn$
declare
  v text;
  v_old text := '\m' || p_alias || '\.created_datetime\M';
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function and p.prosrc ~ v_old;
  if (select count(*) from regexp_matches(v, v_old, 'g')) <> p_places then
    raise exception '%: not % places that read the moment of %', p_function, p_places, p_alias using errcode = 'DKG11';
  end if;
  execute regexp_replace(v, v_old, case when p_column is null then format('coalesce(%1$s.happened_at, %1$s.created_datetime)', p_alias) else p_alias || '.' || p_column end, 'g');
end
$fn$;
revoke execute on function pg_temp.happened(text, text, integer, text) from public, anon;

-- One function by its lines: each anchor stands there exactly once.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.patch(text, text[]) from public, anon;

do $days$
declare r record;
begin
  for r in select * from (values
    -- the bank
    ('bank_line_to_clarify', 'c', 1), ('unreconcile_bank_line_out_v1', 'v_further', 1), ('unreconcile_bank_line_out_v1', 'v_next', 1),
    -- purchases and what is paid for them
    ('asset_candidate_lines_v1', 'd', 1), ('compute_postings', 'a', 2), ('purchase_credit_note_json', 'a', 2), ('purchase_obligation_json', 'a', 2),
    ('purchase_order_json', 'o', 1), ('einvoice_account_to_pay', 's', 1),
    -- orders and stock
    ('customer_order_events', 'o', 1), ('customer_order_events', 'r', 1), ('customer_order_json', 'o', 1), ('remote_order_json', 'o', 1),
    ('stock_count_history_v1', 'c', 1), ('item_effective_core', 'h', 2),
    -- the till. The German export takes receipts by the day they were finished and closings by their business day, both days of the
    -- business: money put in, taken out or given back, and the tills, belong to the same days, or a closing would not add up. The
    -- records of the signing unit stand beside them in the export with their own, real time, which nothing here changes.
    ('counter_dsfinvk_period_v1', 't', 3), ('counter_dsfinvk_period_v1', 'e', 4), ('counter_dsfinvk_period_v1', 'f', 4), ('counter_dsfinvk_period_v1', 'd', 1),
    ('counter_journal_on_event', 'new', 2), ('till_bill_day', 'e', 1), ('till_book_receipts', 'c', 3), ('till_in_returns_v1', 'f', 1), ('till_in_returns_v1', 'g', 2),
    ('till_postings', 'f', 3), ('till_report_months_v1', 'f', 1), ('till_session_moves', 'c', 1), ('till_session_moves', 'f', 1), ('till_session_moves', 'k', 1),
    -- the statement of a customer and the check of a period
    ('customer_statement_items_of', 'br', 1), ('period_check_exports', 'u', 1), ('period_check_moves', 'u', 1)
  ) t(f, a, n) loop
    perform pg_temp.happened(r.f, r.a, r.n);
  end loop;
end
$days$;
-- a credit that is moved has a date of its own already
select pg_temp.happened('customer_statement_items_of', 'cm', 2, 'moved_at');
select pg_temp.happened('customer_statement_moves', 'cm', 1, 'moved_at');
select pg_temp.happened('customer_statement_period_v1', 'cm', 1, 'moved_at');
select pg_temp.patch('period_check_moves', array[
  [$a$c.created_datetime as at, 'moved' as what$a$, $a$c.moved_at as at, 'moved' as what$a$],
  [$a$c.created_datetime, 'reversed'$a$, $a$coalesce(c.happened_at, c.created_datetime), 'reversed'$a$]]);
select pg_temp.patch('purchase_settlements', array[
  ['a.amount_cents, a.created_datetime, o.purchase_id', 'a.amount_cents, coalesce(a.happened_at, a.created_datetime) as happened, o.purchase_id'],
  ['(a.created_datetime at time zone ws.tz)', '(coalesce(a.happened_at, a.created_datetime) at time zone ws.tz)'],
  ['x.amount_cents, x.created_datetime', 'x.amount_cents, x.happened'],
  ['c.amount_cents, c.created_datetime, null', 'c.amount_cents, coalesce(c.happened_at, c.created_datetime), null'],
  ['(c.created_datetime at time zone ws.tz)', '(coalesce(c.happened_at, c.created_datetime) at time zone ws.tz)']]);
select pg_temp.patch('stock_lot_vat', array[
  ['l.id, l.created_datetime,', 'l.id, coalesce(l.happened_at, l.created_datetime) as happened,'],
  ['h.created_datetime', 'coalesce(h.happened_at, h.created_datetime)'],
  ['me.workspace_id, me.created_datetime)', 'me.workspace_id, me.happened)'],
  ['(g.created_datetime, g.id) < (me.created_datetime, me.id)', '(g.happened, g.id) < (me.happened, me.id)']]);
-- The journal of the till writes the settings of a till as they are; the new column is none, so a real business signs what it did before.
do $till$
declare
  v text := pg_get_functiondef('public.counter_journal_on_event()'::regprocedure);
begin
  if v !~ 'v_new - public\.system_column_names\(\)' then raise exception 'counter_journal_on_event: the settings of a till are not there' using errcode = 'DKG11'; end if;
  execute replace(v, 'public.system_column_names()', '(public.system_column_names() || ''happened_at''::text)');
end
$till$;

-- ── 3. the setup levels ──────────────────────────────────────────────────────────────────────────────────────────────
-- What is open in the country is asked for the day of the business. Beside each helper that knew only the day of the server stands one
-- that is handed the day; the old one stays for a caller without a business.
do $levels$
declare
  f text;
  v text;
begin
  foreach f in array array['setup_current_levels', 'setup_current_additions'] loop
    v := pg_get_functiondef(format('public.%I(jsonb, text)', f)::regprocedure);
    if (length(v) - length(replace(v, 'feature_available_in(p_country, f)', ''))) <> length('feature_available_in(p_country, f)') then
      raise exception '%: not one question for the country', f using errcode = 'DKG11';
    end if;
    execute replace(replace(v, f || '(p_flags jsonb, p_country text)', f || '_on(p_flags jsonb, p_country text, p_on date)'), 'feature_available_in(p_country, f)', 'feature_available_in_on(p_country, f, p_on)');
    execute format('revoke execute on function public.%I(jsonb, text, date) from public, anon, authenticated', f || '_on');
  end loop;
end
$levels$;
comment on function public.setup_current_levels_on(jsonb, text, date) is 'The setup level each process of a business has reached, by what its country offers on a day.';
comment on function public.setup_current_additions_on(jsonb, text, date) is 'Which additions of a business are on, off or on in part, by what its country offers on a day.';
do $callers$
declare
  r record;
  v text;
  c_country constant text := '(select country_code from public.workspaces where id = c.workspace_id))';
begin
  for r in select * from (values ('mcp_op_apply_setup_levels', 1), ('mcp_op_get_setup_status', 1), ('mcp_op_list_setup_levels', 2)) t(f, n) loop
    select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.f;
    if (select count(*) from regexp_matches(v, 'setup_current_(levels|additions)\(', 'g')) <> r.n or (length(v) - length(replace(v, c_country, ''))) <> r.n * length(c_country) then
      raise exception '%: not % questions for the setup levels', r.f, r.n using errcode = 'DKG11';
    end if;
    execute regexp_replace(replace(v, c_country, left(c_country, -1) || ', public.business_country_day(c.workspace_id))'), 'setup_current_(levels|additions)\(', 'setup_current_\1_on(', 'g');
  end loop;
  v := pg_get_functiondef('public.setup_levels_plan(uuid, jsonb)'::regprocedure);
  if (select count(*) from regexp_matches(v, 'setup_current_(levels|additions)\(v_flags, v_country\)', 'g')) <> 3
     or (select count(*) from regexp_matches(v, 'feature_available_in\(v_country, f\)', 'g')) <> 2 then
    raise exception 'setup_levels_plan: not five questions for the country' using errcode = 'DKG11';
  end if;
  execute regexp_replace(regexp_replace(v, 'setup_current_(levels|additions)\(v_flags, v_country\)', 'setup_current_\1_on(v_flags, v_country, public.business_country_day(p_workspace_id))', 'g'),
    'feature_available_in\(v_country, f\)', 'feature_available_in_on(v_country, f, public.business_country_day(p_workspace_id))', 'g');
end
$callers$;

select public.set_deskilo_schema_version(1536);
