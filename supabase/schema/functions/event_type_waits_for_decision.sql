-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_type_waits_for_decision(p_type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_type in ('payment', 'expense', 'service_charge', 'quota', 'reservation_delete', 'invoice_writeoff', 'role_change', 'member_join', 'reservation', 'space_reservation', 'invoice_payment', 'price_negotiation', 'expense_schedule', 'expense_repartition', 'usage_correction', 'usage_record_delete', 'payment_terms_change', 'invoice_issue', 'invoice_void', 'refund', 'member_status_change', 'subscription_change', 'matrix_change', 'lease_change', 'commitment_variance') then true
    when p_type in ('adjustment', 'badge_security_alert', 'credential_change', 'invoice_issued', 'invoice_payment_reversed', 'invoice_reminder', 'kiosk_device', 'payment_attempt_unreadable', 'payment_instructions_change', 'privacy_incident', 'settlement_review', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested', 'supplier_party_link', 'member_roles_left', 'party_link_requested', 'session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved') then false
  end;
$function$
