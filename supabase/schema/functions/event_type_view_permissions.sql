-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_type_view_permissions(p_type text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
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
$function$
