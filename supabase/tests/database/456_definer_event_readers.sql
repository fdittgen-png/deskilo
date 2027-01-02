-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4143 (0803): every server function that runs with its definer's rights and
-- reads public.events applies the events' reading rule (event_readable or
-- event_readable_by, or
-- each type's restrictive rule where it returns only the caller''s own events)
-- or is listed below with what it returns. Read from the database itself:
-- every routine with SECURITY DEFINER, whatever wrote or patched it, keyed by
-- its signature. The list is closed: a new reader fails until it applies the
-- rule or is listed; an entry that no longer exists, no longer reads events,
-- or now applies the rule fails too. test/lint/definer_event_readers_test.dart
-- checks each listed signature against the effective contract, and holds the list's length.
begin;
select plan(6);

create temp table listed (sig text primary key, reason text not null check (length(reason) > 0));
insert into listed (sig, reason) values
  ('me_bookings_page(uuid,timestamp with time zone,timestamp with time zone,uuid,text,timestamp with time zone,uuid)',
   'callable by the service role only: whether a decision on a booking of the person it is given is still open, yes or no, and nothing else of the event'),
  ('own_role_change(uuid,uuid,text,text[],jsonb,integer,boolean,boolean)',
   'callable by the service role only: finds the change of a role of the business that still waits; answers its id and that it waits'),
  ('role_change_waits(uuid,uuid,jsonb,text[])',
   'callable by the service role only: finds the same change of a role that still waits; answers only its id'),
  ('request_member_status_change(uuid,text,uuid)',
   'finds the change of status that still waits for its decision, for whoever manages the members; answers only its id and that it waits'),
  ('former_member_stays_customer_v1(uuid,uuid,integer,uuid)',
   'finds the leaving that still waits for its decision, to write the choice on it, for whoever manages the customers and the members; answers no event, only that the choice waits'),
  ('absence_answer(uuid)',
   'callable by the service role only: the answer of the absence commands, an absence with the id of the request it waits for'),
  ('absence_sessions_v1(uuid,uuid)',
   'the classes one absence touches: of its request only the end it asks for, for whoever reads that absence (absence_reader)'),
  ('absences_v1(uuid,date,date)',
   'the absences the caller reads (absence_reader): of a request its id, the day it asks for and whether it ran out, only where the whole absence is read'),
  ('admin_create_reservation_for(uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('badge_auth_verify(text,text,text,uuid,text)',
   'callable by the service role only'),
  ('bank_line_status(bank_statement_lines)',
   'callable by the service role only'),
  ('bank_line_take_back(uuid,uuid,uuid,uuid,text,uuid)',
   'callable by the service role only: reads who assigned the payment that takes the first place on the movement, and returns the id of its own record'),
  ('bank_line_unmatch_part(uuid,uuid,bank_statement_lines,uuid,uuid,text,uuid)',
   'callable by the service role only'),
  ('bank_lines_standing(uuid,date,date)',
   'callable by the service role only: says of a movement that a match on it waits, nothing of the event'),
  ('bank_line_recorded(bank_statement_lines,jsonb,jsonb,integer,integer)',
   'callable by the service role only: of a payment recorded by hand that a payout holds, the way it was paid; of the event itself nothing'),
  ('recorded_payments_open(uuid,date,date)',
   'callable by the service role only: the payments recorded by hand that no movement brought yet, each with the way it was paid; of the event itself nothing'),
  ('request_not_waiting(uuid,text,uuid,jsonb)',
   'callable by nobody but the functions of the server: refuses what the caller asks for a second time while the first still waits, with its id only'),
  ('clear_sample_data(uuid,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (deletes the sample batch)'),
  ('create_expense_schedule(uuid,text,integer,date,text,integer,integer,date,text,uuid)',
   'writes or checks: returns the id of the agreement the caller proposed, or refuses the same one of the caller''s own that still waits, with its id'),
  ('create_sample_data(uuid,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (records the sample batch)'),
  ('counter_invoice_part_confirm(uuid,uuid)',
   'callable by the service role only'),
  ('counter_invoice_payment_reverse_v1(uuid,uuid,uuid,uuid,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('decide_workspace_application(uuid,boolean,text,uuid)',
   'hands the decision to respond_to_event, which applies its own checks; returns nothing'),
  ('distribute_expense(uuid,text,integer,text,text,jsonb,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('einvoice_account_to_pay(einvoice_inbox)',
   'callable by the service role only: one word on the account to pay to, for which it compares when an expense was decided; no event'),
  ('einvoice_match_candidates(uuid)',
   'expense rows only, to holders of approveExpenses, the expense''s reading right'),
  ('move_reservation(uuid,uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone)',
   'writes or checks: returns nothing, or a refusal about a booking the caller may change (a pending decision on it refuses the move)'),
  ('update_reservation(uuid,timestamp with time zone,timestamp with time zone)',
   'writes or checks: returns nothing, or a refusal about a booking the caller may change'),
  ('financial_command_outcome_v1(uuid,uuid)',
   'returns only the caller''s own events, none of a restricted type'),
  ('invoice_lines_for(uuid,text)',
   'refuses as member_statement does; of the event only whether the service it names is an article from the stock'),
  ('invoice_payment_received(uuid)',
   'callable by the service role only'),
  ('credit_note_refund_needs_approval(uuid,integer)',
   'callable by the service role only'),
  ('invoice_balance(uuid)',
   'callable by the service role only: adds up the payments of one invoice that wait, nothing of the event'),
  ('invoice_paid_answer(uuid)',
   'callable by the service role only: whether an invoice is paid and since which day, for which a payment that waits does not count; no event'),
  ('invoice_standing(uuid)',
   'callable by the service role only: the state of an invoice, unpaid while the request of a collective invoice that owes nothing waits or was refused; no event'),
  ('invoice_payments_standing(uuid,uuid[])',
   'callable by the service role only (the payments behind the receipts of the books: when a payment was decided, no event)'),
  ('join_workspace(text)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (the joiner''s own request)'),
  ('kpi_item_margins(uuid,text,text)',
   'sums of service charges under the figures'' own reading right (kpi_readable); no row, type or content'),
  ('kpi_pending_actions_current(uuid,text,text)',
   'one aggregate count under the analytics right (kpi_overview_scope); no row, type or content'),
  ('lease_apply_actor(uuid)',
   'callable by the service role only'),
  ('match_einvoice(uuid,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('mcp_op_request_reservation_deletion(mcp_call_context,jsonb)',
   'callable by the service role only'),
  ('mcp_op_respond_to_validation(mcp_call_context,jsonb)',
   'callable by the service role only; the status of the event it handed to respond_to_event, which applies its own checks'),
  ('message_ref_workspace(text,uuid)',
   'callable by the service role only'),
  ('my_finance_overview_v2()',
   'amounts of the invoices of the caller''s own financial subjects (their member rows and live billing grants); no event'),
  ('my_finance_overview()',
   'amounts of the caller''s own invoices; no event'),
  ('open_claim_invoices(uuid)',
   'callable by the service role only'),
  ('payment_attempt_notice(uuid,uuid,text)',
   'callable by the service role only (writes the notice)'),
  ('payment_invoice_capacity_v1(uuid,uuid)',
   'amounts of invoices under its own right; no event'),
  ('period_check_exports(uuid,uuid,date,date,text,datemultirange)',
   'callable by the service role only (a part of period_check_v1: when a payment was decided, no event)'),
  ('period_check_moves(uuid,timestamp with time zone,timestamp with time zone)',
   'callable by the service role only (a part of period_check_v1: amounts and days of payments, no event)'),
  ('quote_deposit_json(uuid)',
   'callable by the service role only: whether a payment recorded for a quote''s deposit still waits for its decision, yes or no, for whoever reads the quote or the order'),
  ('record_payment(uuid,uuid,integer,text,text,date,text,uuid[],uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (a repeat under the same request id returns the id of the caller''s own first declaration)'),
  ('record_standalone_payment_v1(uuid,uuid,integer,text,text,date,uuid[],uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (a repeat under the same request id returns the id of the caller''s own first declaration)'),
  ('record_badge_auth_failure(text,uuid,uuid,uuid)',
   'callable by the service role only'),
  ('record_sole_decision(uuid,uuid,text,bigint,text,uuid,uuid)',
   'callable by the service role only; the kind and id of the request just decided, written into its record'),
  ('release_invoice_payment(uuid)',
   'callable by the service role only'),
  ('request_house_membership(uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (the requester''s own request)'),
  ('request_invoice_writeoff(uuid,text)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('request_quota_extension(uuid,text,integer,uuid)',
   'writes or checks: returns the id of the caller''s own request for more half days, or refuses the same one of theirs that still waits, with its id'),
  ('request_usage_correction(uuid,text)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('reset_workspace(uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on (deletes the business''s records)'),
  ('sell_guest_pass(uuid,uuid,jsonb,uuid,timestamp with time zone,timestamp with time zone,uuid,boolean,text,integer)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('send_workspace_application_message(uuid,text,uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on, after can_discuss_workspace_application, which applies the rule'),
  ('session_room_reservation_release(uuid,uuid,boolean)',
   'callable by the service role only; locks the approval a reservation waits for and returns the reservation, no event'),
  ('stock_low_rows(uuid,uuid)',
   'callable by the service role only; the reorder points at or below their level, from the ledger: no event'),
  ('stock_reorder_check(uuid)',
   'writes or checks: returns nothing (opens or ends the point''s own stock_low notice)'),
  ('stock_move_v1(uuid,uuid,jsonb,text,timestamp with time zone,jsonb)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('sweep_pending_events(uuid)',
   'writes or checks: returns an id, nothing, or a refusal about the object the caller acts on'),
  ('unallocate_bank_line_v1(uuid,uuid,text,uuid)',
   'writes or checks: returns the caller''s own movement and the invoices it still pays, or a refusal about it'),
  ('vat_input_amounts(uuid,date,date)',
   'callable by the service role only'),
  ('cancel_reservation(uuid)',
   'writes or checks: returns nothing, or a refusal about the booking the caller acts on'),
  ('take_invoice_payment_v1(uuid,uuid,integer,text,date,text,uuid)',
   'writes or checks: the payment it just recorded on the invoice, or the request that payment waits for; a repeat under the same request id returns the answer of the caller''s own first call'),
  ('settle_recorded_event(uuid)',
   'callable by the service role only: confirms the request a command just recorded, and says whether it did'),
  ('stuck_decision_events(uuid,uuid)',
   'callable by the service role only: the requests of people without a login, each with whether the given member may decide it'),
  ('unchosen_plan_people(uuid)',
   'callable by the service role only: whether a change of somebody''s share is on record; no event is returned'),
  ('unchosen_plans_clear_v1(uuid,text,uuid[])',
   'writes or checks: returns counts, or a refusal about the list the caller acts on, under the right to manage members'),
  ('withdraw_payment_declaration(uuid)',
   'returns only the caller''s own events, none of a restricted type'),
  ('withdraw_event_v1(uuid,uuid,uuid)',
   'writes or checks: returns the id of the caller''s own request, or a refusal about it');

create function pg_temp.readers() returns table (sig text, applies boolean) language sql stable as $$
  select p.oid::regprocedure::text,
         p.prosrc ~* '\m(event_readable|event_readable_by|event_type_restriction_holds)\s*\('
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prosecdef and p.prorettype <> 'trigger'::regtype
     and (p.prosrc ~* '(\m(from|join)|,)\s+(only\s+)?("?public"?\s*\.\s*)?"?events"?\M'
          or p.prosrc ~* '\mupdate\s+(only\s+)?("?public"?\s*\.\s*)?"?events"?\M[^;]*\mreturning\M');
$$;

select is((select coalesce(string_agg(r.sig, ', ' order by r.sig), '') from pg_temp.readers() r
            where not r.applies and r.sig not in (select sig from listed)), '',
  'every server function that reads events applies the reading rule or is listed with what it returns');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            where l.sig not in (select r.sig from pg_temp.readers() r)), '',
  'every listed function exists and reads events');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            join pg_temp.readers() r on r.sig = l.sig where r.applies), '',
  'no listed function applies the rule: it leaves the list');
select is((select string_agg(r.sig, ', ' order by r.sig) from pg_temp.readers() r where r.applies),
  'calendar_items(uuid,timestamp with time zone,timestamp with time zone,text[],uuid), '
  || 'can_discuss_workspace_application(uuid), decision_waits_v1(uuid), export_my_data(uuid), mcp_read_v1(uuid,members,text,jsonb), '
  || 'mcp_target(uuid,text,jsonb), '
  || 'me_calendar_page(uuid,timestamp with time zone,timestamp with time zone,timestamp with time zone,text,integer), '
  || 'my_waiting_v1(), my_workspace_applications(timestamp with time zone,uuid), purchase_sole_decisions(uuid,uuid), '
  || 'respond_to_event(uuid,boolean), '
  || 'session_late_check_in_v1(uuid,uuid,uuid), stuck_decisions_settle_v1(uuid,uuid,uuid,text,boolean)',
  'the readers that apply the rule');

-- a reader under a quoted, schema-less name, made definer afterwards, is
-- found; one that applies the rule passes
create function public.zz_fixture_reader(p_ws uuid) returns bigint language sql stable as
  $f$ select count(*) from "events" e where e.workspace_id = p_ws $f$;
alter function public.zz_fixture_reader(uuid) security definer;
create function public.zz_fixture_only(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from only public.events e where e.workspace_id = p_ws $f$;
create function public.zz_fixture_comma(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from public.members m, public.events e where e.actor_member_id = m.id and m.workspace_id = p_ws $f$;
create function public.zz_fixture_returning(p_id uuid) returns text language sql volatile security definer as
  $f$ update public.events set payload = payload where id = p_id returning type $f$;
create function public.zz_fixture_ruled(p_ws uuid) returns bigint language sql stable security definer as
  $f$ select count(*) from public.events e where e.workspace_id = p_ws
        and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id) $f$;
select is((select string_agg(r.sig || ':' || r.applies, ', ' order by r.sig) from pg_temp.readers() r
            where r.sig like 'zz_fixture_%'),
  'zz_fixture_comma(uuid):false, zz_fixture_only(uuid):false, zz_fixture_reader(uuid):false, '
  || 'zz_fixture_returning(uuid):false, zz_fixture_ruled(uuid):true',
  'a reader is found whatever its name''s form, through only, a comma join or an update that returns, '
  || 'and however it became definer; the rule is seen in its source');
select is((select coalesce(string_agg(l.sig, ', ' order by l.sig), '') from listed l
            where l.reason like 'callable by the service role only%'
              and has_function_privilege('authenticated', l.sig::regprocedure, 'execute')), '',
  'every entry listed as callable by the service role only is not executable by a signed-in client');

select * from finish();
rollback;
