-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A test business on a chosen date writes and compares its money with that date: invoices, payments, bank, reminders, books, taxes.
-- A row that would get the time of the server by itself gets the time of its business. A business without a chosen date gets now()
-- from business_now, as before.

-- What a function asks for: every now() of it becomes the time of its business. The number of places is part of the line: a function
-- that somebody changed meanwhile stops here instead of being changed in half.
create or replace function pg_temp.on_business_time(p_moment text, p_functions text) returns void language plpgsql as $fn$
declare
  f text;
  v_name text;
  v_places integer;
  v_def text;
begin
  foreach f in array string_to_array(p_functions, ', ') loop
    v_name := split_part(f, ' ', 1);
    v_places := split_part(f, ' ', 2)::integer;
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_name;
    if (length(v_def) - length(replace(v_def, 'now()', ''))) <> v_places * length('now()') then
      raise exception '%: not % places that ask for the time', v_name, v_places using errcode = 'DKG11';
    end if;
    execute replace(v_def, 'now()', 'public.business_now(' || p_moment || ')');
  end loop;
end
$fn$;
revoke execute on function pg_temp.on_business_time(text, text) from public, anon;

-- The same for one function by its lines: each anchor stands there exactly once.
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

-- ── 1. what a row fills in by itself ─────────────────────────────────────────────────────────────────────────────────
create function public.business_time_stamp() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
  v_col text;
begin
  if v_moment = now() then return new; end if; -- real time: the business has no chosen date
  foreach v_col in array tg_argv loop
    -- Only what this transaction took from the clock of the server: a moment that was handed in stays as it is.
    if (to_jsonb(new) ->> v_col)::timestamptz between now() and clock_timestamp() then -- real time: the default of the column
      new := jsonb_populate_record(new, jsonb_build_object(v_col, v_moment));
    end if;
  end loop;
  return new;
end
$function$;
revoke execute on function public.business_time_stamp() from public, anon, authenticated;
comment on function public.business_time_stamp() is 'Puts the time of the business into the named columns of a new row where the row would have got the time of the server.';

-- It runs before every other trigger of its table, which read the date of the row: triggers run in the order of their names.
do $stamps$
declare r record;
begin
  for r in select * from (values
  ('book_periods', 'closed_at'),
  ('counter_journal_entries', 'occurred_at'),
  ('counter_payment_reversals', 'reversed_at'),
  ('counter_till_sessions', 'opened_at'),
  ('customer_order_invoicings', 'invoiced_at'),
  ('customer_quote_conversions', 'converted_at'),
  ('customer_quote_decisions', 'recorded_at'),
  ('customer_quote_deposits', 'asked_at'),
  ('event_decisions', 'decided_at'),
  ('events', 'created_at'),
  ('expense_occurrences', 'created_at'),
  ('goods_deliveries', 'delivered_at'),
  ('goods_home_vat_records', 'recorded_at'),
  ('goods_proof_records', 'recorded_at'),
  ('guest_passes', 'sold_at'),
  ('interworkspace_changes', 'made_at'),
  ('interworkspace_orders', 'proposed_at'),
  ('invoice_dunning_holds', 'placed_at'),
  ('invoice_link_deliveries', 'delivered_at'),
  ('invoice_match_history', 'at'),
  ('invoice_match_payments', 'matched_at'),
  ('invoice_matches', 'matched_at'),
  ('invoice_reminders', 'sent_at'),
  ('invoices', 'issued_at'),
  ('ledger_credit_moves', 'moved_at'),
  ('ledger_entries', 'created_at'),
  ('member_credit_uses', 'created_at'),
  ('member_credits', 'purchased_at'),
  ('price_negotiations', 'created_at'),
  ('remote_orders', 'acted_at'),
  ('service_fulfilment_transitions', 'occurred_at'),
  ('setting_values', 'valid_from'),
  ('stock_repacks', 'made_at'),
  ('vat_declarations', 'created_at')
  ) t(tab, cols) loop
    execute format('create trigger a0_business_time before insert on public.%I for each row when (coalesce(current_setting(''deskilo.clock'', true), '''') <> ''-'') execute function public.business_time_stamp(%s)',
      r.tab, (select string_agg(quote_literal(c), ', ') from unnest(string_to_array(r.cols, ' ')) c));
  end loop;
end
$stamps$;

-- ── 2. the functions of money ────────────────────────────────────────────────────────────────────────────────────────
do $times$
declare r record;
begin
  for r in select * from (values
('v_ws', 'allocate_bank_line_v1 3, attach_bank_line_payment_v1 1, bank_line_refund_core 1, match_bank_line_v1 1, reconcile_bank_line_out_v1 1, release_dunning_hold 1, review_bank_line_v1 1, take_bank_line_payment_v1 1'),
  ('p_ws', 'bank_line_unmatch_part 1'),
  ('v_r.workspace_id', 'apply_expense_repartition 2, credit_note_refund_apply 1'),
  ('p_workspace', 'store_setting 1'),
  ('v_ws.id', 'sweep_payment_reminders 1'),
  ('p_lease.workspace_id', 'lease_after_json 1'),
  ('d.workspace_id', 'refuse_einvoice_v1 1'),
  ('v_o.workspace_id', 'confirm_expense_occurrence 1'),
  ('v_review.workspace_id', 'mark_settlement_review_handled_v1 1'),
  ('v_decl.workspace_id', 'mark_vat_declaration_submitted 1'),
  ('v_member.workspace_id', 'rebalance_member_credits 1'),
  ('v_send.workspace_id', 'reminder_email_record 1'),
  ('c.workspace_id', 'reservation_charge_reverse 1'),
  ('v_c.workspace_id', 'resolve_supplier_review 1'),
  ('p_use.workspace_id', 'use_catalogue_give_back 2'),
  ('new.workspace_id', 'apply_expense_repartition_decision 1, apply_negotiation_on_decision 2, book_period_dated_guard 1, book_period_match_guard 1, invoice_legal_language_freeze 1, invoice_legal_paper_freeze 1, invoice_provenance_stamp 1, invoice_match_last_day 1, invoice_part_dated 1'),
  ('p_workspace_id', 'apply_supplier_credit_note_v1 1, billing_run_failed 1, close_book_period_v1 1, confirm_asset_valuations_v1 1, decide_asset_v1 1, decide_purchase_v1 2, distribute_expense 1, expense_vat_payload 1, invoice_credit_note_lines_core 1, invoice_credit_note_whole_core 1, create_invoice 3, invoice_issue_format_locale 1, record_applied_event 1, record_member_reimbursement_v1 1, record_supplier_payment_v1 1, release_purchase_hold_v1 1, reopen_book_period_v1 1, save_vat_declaration 1, sell_credit 2, settle_invoices 2, standalone_invoice_issue_core 1, take_invoice_payment_v1 1, withdraw_event_v1 1'),
  ('v_invoice.workspace_id', 'credit_note_refund_pay 2, match_invoice_part 2, record_invoice_reminder 1, void_invoice 1'),
  ('v_doc.workspace_id', 'match_einvoice 1, reject_einvoice 1'),
  ('v_event.workspace_id', 'release_invoice_payment 1, respond_to_event 4, settle_recorded_event 1, withdraw_payment_declaration 1'),
  ('v_intent.workspace_id', 'review_payment_reversal_v1 1, withdraw_payment_claim 1')
  ) t(moment, functions) loop
    perform pg_temp.on_business_time(r.moment, r.functions);
  end loop;
end
$times$;

-- Both kinds of time in one function.
select pg_temp.patch('begin_reminder_email_v1', array[
  [$a$>= now() - c_stuck);$a$, $a$>= now() - c_stuck); -- real time: how long a sending may take$a$],
  [$a$_core(p_invoice_id, now());$a$, $a$_core(p_invoice_id, public.business_now(p_workspace_id));$a$]]);
select pg_temp.patch('sweep_payment_reminders', array[
  [$a$:= clock_timestamp();$a$, $a$:= clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('invoice_part_dated', array[
  [$a$:= clock_timestamp();$a$, $a$:= clock_timestamp(); -- real time: the order of entry$a$]]);
select pg_temp.patch('billing_customer_becomes_member_v1', array[
  [$a$g.expires_at > now());$a$, $a$g.expires_at > now()); -- real time: a link of access$a$]]);
-- Both kinds of time in one function, told apart by the line: a line with the pattern keeps real time and says why.
create or replace function pg_temp.by_line(p_function text, p_moment text, p_business integer, p_pattern text, p_real integer, p_reason text) returns void language plpgsql as $fn$
declare
  v text;
  v_lines text[];
  v_real integer := 0;
  v_business integer := 0;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  v_lines := string_to_array(v, E'\n');
  for i in 1 .. array_length(v_lines, 1) loop
    if v_lines[i] !~ '(now|clock_timestamp)\(\)' then continue; end if;
    if v_lines[i] ~ p_pattern then
      v_lines[i] := v_lines[i] || ' -- real time: ' || p_reason;
      v_real := v_real + 1;
    else
      v_business := v_business + (length(v_lines[i]) - length(replace(v_lines[i], 'now()', ''))) / length('now()');
      v_lines[i] := replace(v_lines[i], 'now()', 'public.business_now(' || p_moment || ')');
    end if;
  end loop;
  if v_real <> p_real or v_business <> p_business then
    raise exception '%: % lines keep real time and % places change', p_function, v_real, v_business using errcode = 'DKG11';
  end if;
  execute array_to_string(v_lines, E'\n');
end
$fn$;
select pg_temp.by_line('record_national_channel_acceptance_v1', '', 0, 'p_accepted_at', 1, 'the receipt of an outside channel');

-- A moment that the caller leaves out: the functions fill it in themselves, so that they know whose.
select pg_temp.patch('invoice_dunning_state', array[
  ['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone'], ['_core(p_invoice_id, p_at)', '_core(p_invoice_id, coalesce(p_at, public.business_now(v_ws)))']]);
select pg_temp.patch('member_credit_balance', array[['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone']]);
select pg_temp.patch('member_credit_balance_of', array[
  ['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone'], ['c.expires_at > p_at', 'c.expires_at > coalesce(p_at, public.business_now(c.workspace_id))']]);
select pg_temp.patch('number_sequence_format', array[
  ['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone'],
  [$a$'year'       then to_char(p_at$a$, $a$'year'       then to_char(coalesce(p_at, public.business_now(p_workspace_id))$a$],
  [$a$'year_month' then to_char(p_at$a$, $a$'year_month' then to_char(coalesce(p_at, public.business_now(p_workspace_id))$a$]]);
select pg_temp.patch('number_sequence_period_key', array[
  ['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone'],
  [$a$'yearly'  then to_char(p_at$a$, $a$'yearly'  then to_char(coalesce(p_at, public.business_now(p_workspace_id))$a$],
  [$a$'monthly' then to_char(p_at$a$, $a$'monthly' then to_char(coalesce(p_at, public.business_now(p_workspace_id))$a$]]);

-- Both are parts of the next number of a document and are asked by the server only.
revoke execute on function public.number_sequence_format(uuid, public.number_sequences, bigint, timestamptz), public.number_sequence_period_key(uuid, text, timestamptz) from public, anon, authenticated;

-- ── 3. the tables of a country ───────────────────────────────────────────────────────────────────────────────────────
-- What applies in a country is asked for a day. The functions that knew only the day of the server stay for a caller without a
-- business; beside each stands one that is handed the day. For a business in real time that is the same day of the server.
create or replace function pg_temp.for_a_day(p_function text, p_table boolean default false) returns void language plpgsql as $fn$
declare
  -- what stands in the function today and stays the answer for a caller without a business
  c_day constant text := $o$current_date$o$;
  v_oid oid;
  v text;
  v_head text;
  v_call text;
begin
  select p.oid, pg_get_functiondef(p.oid),
         format('public.%I_on(%s, %s)', p.proname, (select string_agg(a, ', ' order by i) from unnest(p.proargnames[1:p.pronargs]) with ordinality u(a, i)), c_day)
    into strict v_oid, v, v_call from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  if (length(v) - length(replace(v, c_day, ''))) <> 2 * length(c_day) then
    raise exception '%: not two places that ask for the day', p_function using errcode = 'DKG11';
  end if;
  execute replace(replace(v, c_day, 'p_on'), format('public.%s(%s)', p_function, pg_get_function_arguments(v_oid)),
                  format('public.%s_on(%s, p_on date)', p_function, pg_get_function_arguments(v_oid)));
  v_head := regexp_replace(split_part(v, 'AS $function$', 1), 'LANGUAGE \w+', 'LANGUAGE sql');
  execute v_head || 'AS $function$' || E'\n  select ' || case when p_table then '* from ' else '' end || v_call || E' -- real time: no business is known\n$function$';
end
$fn$;
select pg_temp.for_a_day('feature_available_in');
select pg_temp.for_a_day('issuing_gate_of');
select pg_temp.for_a_day('tax_threshold_cents');
select pg_temp.for_a_day('vat_tax_point_policy', true);
revoke execute on function public.feature_available_in_on(text, text, date), public.issuing_gate_of_on(text, date), public.tax_threshold_cents_on(text, text, date),
  public.vat_tax_point_policy_on(text, date) from public, anon, authenticated;
grant execute on function public.feature_available_in_on(text, text, date) to authenticated;
comment on function public.feature_available_in_on(text, text, date) is 'Whether a function of the app is open in a country on a day.';
comment on function public.issuing_gate_of_on(text, date) is 'What a country asks of who issues invoices on a day.';
comment on function public.tax_threshold_cents_on(text, text, date) is 'A threshold of the taxes of a country on a day.';
comment on function public.vat_tax_point_policy_on(text, date) is 'When the tax falls due in a country, by the rule of a day.';

-- A line that keeps the day of the server says why.
create or replace function pg_temp.says_real(p_function text, p_places integer, p_reason text) returns void language plpgsql as $fn$
declare
  c_day constant text := $o$current_date$o$;
  v text;
  v_lines integer;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  select count(*) into v_lines from regexp_split_to_table(v, '\n') l where strpos(l, c_day) > 0 and l !~ '--';
  if v_lines <> p_places then raise exception '%: not % lines with the day of the server', p_function, p_places using errcode = 'DKG11'; end if;
  execute regexp_replace(v, '(' || c_day || '[^\n]*)', '\1 -- real time: ' || p_reason, 'g');
end
$fn$;
select pg_temp.says_real('vat_tax_point', 1, 'no business is known');
select pg_temp.says_real('vat_percent_components', 2, 'no business is known');
select pg_temp.says_real('sales_tax_status', 4, 'nobody handed in a day');
select pg_temp.says_real('sales_tax_zip_rate', 2, 'nobody handed in a day');
select pg_temp.says_real('tax_reference', 2, 'nobody handed in a day');

-- The rule of a business for its tax point, by the day it is handed.
do $basis$
declare v text := pg_get_functiondef('public.vat_tax_point_basis(text, text)'::regprocedure);
begin
  v := replace(replace(replace(v, 'vat_tax_point_basis(p_country text, p_option text)', 'vat_tax_point_basis_on(p_country text, p_option text, p_on date)'),
                       'vat_tax_point_policy(p_country)', 'vat_tax_point_policy_on(p_country, p_on)'), ' IMMUTABLE', ' STABLE');
  if v !~ 'basis_on\(p_country text, p_option text, p_on date\)' or v !~ 'policy_on\(p_country, p_on\)' or v !~ ' STABLE' then
    raise exception 'vat_tax_point_basis: an anchor is not there' using errcode = 'DKG11';
  end if;
  execute v;
end
$basis$;
revoke execute on function public.vat_tax_point_basis_on(text, text, date) from public, anon, authenticated;
comment on function public.vat_tax_point_basis_on(text, text, date) is 'The tax point a business has chosen, by the rule of its country on a day.';

-- The day of the server for a business in real time, in the zone of the server as ever: no rate may begin at another hour than before.
create function public.business_country_day(p_workspace_id uuid) returns date
language sql stable security definer set search_path to 'public' as $function$
  select public.business_now(p_workspace_id)::date
$function$;
revoke execute on function public.business_country_day(uuid) from public, anon, authenticated;
comment on function public.business_country_day(uuid) is 'The day for which a business reads the tables of its country: rates, thresholds and what is open there.';

-- What a person may ask while a page looks up whether something is open: the chosen day of a business of their own, and nothing
-- about any other, not even that it has none.
create function public.business_chosen_day(p_workspace_id uuid) returns date
language plpgsql stable security definer set search_path to 'public' as $function$
declare v_moment timestamptz := public.business_now(p_workspace_id);
begin
  if v_moment = now() then return null; end if; -- real time: the business has no chosen date
  if auth.uid() is not null and not public.is_member_of(p_workspace_id) then return null; end if;
  return v_moment::date;
end
$function$;
revoke execute on function public.business_chosen_day(uuid) from public, anon;
grant execute on function public.business_chosen_day(uuid) to authenticated, service_role;
comment on function public.business_chosen_day(uuid) is 'The day of a test business on a chosen date, for its own people; empty for a business in real time.';

-- Who knows the business hands in its day.
select pg_temp.patch('public_workspace_tax_treatment', array[
  [$a$issuing_gate_of(public.eu_country_code(w.country_code))$a$, $a$issuing_gate_of_on(public.eu_country_code(w.country_code), public.business_country_day(w.id))$a$]]);
select pg_temp.patch('feature_effective', array[
  [$a$public.feature_available_in(w.country_code, p_key)$a$, $a$case when public.business_chosen_day(w.id) is null then public.feature_available_in(w.country_code, p_key)
                 else public.feature_available_in_on(w.country_code, p_key, public.business_chosen_day(w.id)) end$a$]]);
select pg_temp.patch('workspaces_stock_open', array[
  [$a$feature_available_in(old.country_code, 'stockManagement')$a$, $a$feature_available_in_on(old.country_code, 'stockManagement', public.business_country_day(old.id))$a$]]);
select pg_temp.patch('counter_journal_on_switch', array[
  [$a$feature_available_in(old.country_code, 'counterIscaFr')$a$, $a$feature_available_in_on(old.country_code, 'counterIscaFr', public.business_country_day(old.id))$a$],
  [$a$feature_available_in(new.country_code, 'counterIscaFr')$a$, $a$feature_available_in_on(new.country_code, 'counterIscaFr', public.business_country_day(new.id))$a$]]);
select pg_temp.patch('purchase_detail_v1', array[
  [$a$vat_tax_point_policy(public.purchase_tax_country(d.supplier_snapshot, s.country_code, w.country_code))$a$, $a$vat_tax_point_policy_on(public.purchase_tax_country(d.supplier_snapshot, s.country_code, w.country_code), public.business_country_day(w.id))$a$]]);
select pg_temp.patch('purchase_tax_lines', array[
  [$a$vat_tax_point_policy(c.country)$a$, $a$vat_tax_point_policy_on(c.country, public.business_country_day(p_workspace_id))$a$]]);
select pg_temp.patch('national_channel_from_transmission', array[
  [$a$issuing_gate_of(v_cc)$a$, $a$issuing_gate_of_on(v_cc, public.business_country_day(new.workspace_id))$a$]]);
select pg_temp.patch('national_channel_from_verifactu', array[
  [$a$issuing_gate_of('ES')$a$, $a$issuing_gate_of_on('ES', public.business_country_day(new.workspace_id))$a$]]);
select pg_temp.patch('record_national_channel_acceptance_v1', array[
  [$a$issuing_gate_of(v_cc)$a$, $a$issuing_gate_of_on(v_cc, public.business_country_day(p_workspace_id))$a$]]);
select pg_temp.patch('invoice_essentials_missing', array[
  [$a$tax_threshold_cents(v_cc, 'simplified_invoice')$a$, $a$tax_threshold_cents_on(v_cc, 'simplified_invoice', public.business_country_day(p_workspace_id))$a$]]);
select pg_temp.patch('deposit_paid_at_another_rate', array[
  [$a$vat_tax_point_policy(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))$a$, $a$vat_tax_point_policy_on(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code), public.business_country_day(w.id))$a$]]);
select pg_temp.patch('vat_return_parts', array[
  [$a$vat_tax_point_policy(coalesce(inv.legal_snapshot ->> 'seller_country', ''))$a$, $a$vat_tax_point_policy_on(coalesce(inv.legal_snapshot ->> 'seller_country', ''), public.business_country_day(p_workspace_id))$a$],
  [$a$vat_tax_point_basis(v_country, v_option)$a$, $a$vat_tax_point_basis_on(v_country, v_option, public.business_country_day(p_workspace_id))$a$]]);

select public.set_deskilo_schema_version(1530);
