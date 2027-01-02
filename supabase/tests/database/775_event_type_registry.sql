-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3635 (1178): the event types are rows (event_type_entries), and event_type_waits_for_decision and
-- event_type_view_permissions read them. For every type the events_type_check constraint names, and for a type it does
-- not name, the two functions answer exactly what their bodies answered before 1178 (copied here verbatim from the
-- replayed definitions, 1108 with 1166's and 1167's patches) -- except the types added since: 1178's late check-in,
-- which waits for a decision and is read by whoever checks people in, #5255's substitute request (its own pgTAP,
-- 807), what whoever teaches is told (its own pgTAP, 945) and the end of a pass (946). Every type of the constraint has
-- its row. Rolled back.
begin;
select plan(5);

create function pg_temp.old_waits_for_decision(p_type text) returns boolean language sql immutable as $old$
  select case
    when p_type in ('payment', 'expense', 'service_charge', 'quota', 'reservation_delete', 'invoice_writeoff', 'role_change', 'member_join', 'reservation', 'space_reservation', 'invoice_payment', 'price_negotiation', 'expense_schedule', 'expense_repartition', 'usage_correction', 'usage_record_delete', 'payment_terms_change', 'invoice_issue', 'invoice_void', 'refund', 'member_status_change', 'subscription_change', 'matrix_change', 'lease_change', 'commitment_variance') then true
    when p_type in ('adjustment', 'badge_security_alert', 'credential_change', 'invoice_issued', 'invoice_payment_reversed', 'invoice_reminder', 'kiosk_device', 'payment_attempt_unreadable', 'payment_instructions_change', 'privacy_incident', 'settlement_review', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested', 'supplier_party_link', 'member_roles_left', 'party_link_requested', 'session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved') then false
  end;
$old$;
create function pg_temp.old_view_permissions(p_type text) returns text[] language sql immutable set search_path = public as $old$
  select case
    when p_type in ('payment', 'adjustment', 'service_charge', 'invoice_payment',
                    'invoice_payment_reversed',
                    'invoice_writeoff', 'invoice_reminder', 'invoice_issue',
                    'invoice_void', 'refund', 'usage_correction', 'usage_record_delete')
      then array['viewFinances', 'issueInvoices']
    when p_type in ('expense', 'expense_schedule', 'expense_repartition')
      then array['approveExpenses', 'viewFinances']
    when p_type in ('reservation', 'space_reservation', 'reservation_delete')
      then array['manageReservations']
    when p_type = 'quota'
      then array['manageReservations', 'viewFinances', 'issueInvoices']
    when p_type in ('member_join', 'member_status_change', 'subscription_change', 'role_change')
      then array['manageMembers']
    when p_type = 'matrix_change'
      then array['manageRoles', 'manageMembers']
    when p_type = 'price_negotiation'
      then array['viewNegotiations']
    when p_type = 'payment_terms_change'
      then array['paymentTermsEdit', 'viewNegotiations']
    when p_type = 'lease_change'
      then array['manageLease', 'viewFinances']
    when p_type = 'commitment_variance'
      then array['managePurchases', 'viewFinances']
    when p_type = 'badge_security_alert'
      then array['workspaceSettings']
    when p_type in ('payment_instructions_change', 'credential_change')
      then array['manageIntegrations']
    when p_type = 'privacy_incident'
      then array['managePrivacy']
    when p_type = 'invoice_issued'
      then array['viewFinances', 'issueInvoices']
    when p_type in ('settlement_review', 'payment_attempt_unreadable')
      then array['viewFinances']
    when p_type = 'kiosk_device'
      then array['workspaceSettings']
    when p_type = 'stock_low' then array['manageStock', 'managePurchases'] when p_type = 'einvoice_outcome_unknown' then array['issueInvoices'] when p_type = 'stock_count_overdue' then array['manageStock'] when p_type = 'billing_party_link_requested' then array['manageMembers'] when p_type = 'supplier_party_link' then array['managePurchases'] when p_type = 'member_roles_left' then array['manageMembers'] when p_type = 'party_link_requested' then array['manageMembers'] when p_type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved') then array[]::text[] else array['manageConfiguration']
  end;
$old$;
create function pg_temp.types() returns setof text language sql stable as $f$
  select distinct (regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g'))[1]
    from pg_constraint c
   where c.conname = 'events_type_check' and c.conrelid = 'public.events'::regclass
$f$;

select cmp_ok((select count(*)::int from pg_temp.types()), '>', 40, 'the constraint names the event types');
select is((select string_agg(t, ', ' order by t) from pg_temp.types() t
            where not exists (select 1 from public.event_type_entries e where e.event_type = t)),
          null, 'every event type has its row');
select is((select string_agg(t || ': ' || coalesce(public.event_type_waits_for_decision(t)::text, 'null') || ' was '
                             || coalesce(pg_temp.old_waits_for_decision(t)::text, 'null'), '; ' order by t)
             from (select t from pg_temp.types() t where t not in ('session_late_check_in', 'session_substitute', 'session_booked_late', 'session_cancelled_late',
                                                                  'session_below_minimum', 'session_pass_ending', 'session_request_accepted',
                                                                  'session_request_declined', 'session_join_request',
                                                                  'session_room_reservation', 'session_room_reserved',
                                                                  'session_room_moved', 'session_teacher_account', 'sole_decision', 'purchase_tax_qualified', 'purchase_hold_ended', 'member_absence', 'project_time', 'whatsapp_link_broken', 'business_rest', 'member_left') union all select 'no_such_type') x(t)
            where public.event_type_waits_for_decision(t) is distinct from pg_temp.old_waits_for_decision(t)),
          null, 'whether a type waits for a decision is what it was, for every type and for a type with no row');
select is((select string_agg(t || ': ' || public.event_type_view_permissions(t)::text || ' was '
                             || pg_temp.old_view_permissions(t)::text, '; ' order by t)
             from (select t from pg_temp.types() t where t not in ('session_late_check_in', 'session_substitute', 'session_booked_late', 'session_cancelled_late',
                                                                  'session_below_minimum', 'session_pass_ending', 'session_request_accepted',
                                                                  'session_request_declined', 'session_join_request',
                                                                  'session_room_reservation', 'session_room_reserved',
                                                                  'session_room_moved', 'session_teacher_account', 'sole_decision', 'purchase_tax_qualified', 'purchase_hold_ended', 'member_absence', 'project_time', 'whatsapp_link_broken', 'business_rest', 'member_left') union all select 'no_such_type') x(t)
            where public.event_type_view_permissions(t) is distinct from pg_temp.old_view_permissions(t)),
          null, 'who reads a type is what it was, for every type and for a type with no row');
select is(public.event_type_waits_for_decision('session_late_check_in')::text || ' '
          || public.event_type_view_permissions('session_late_check_in')::text,
          'true {checkInSessions}', 'the late check-in waits for a decision and is read by whoever checks people in');

select * from finish();
rollback;
