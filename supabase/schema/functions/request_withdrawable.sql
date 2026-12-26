-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_withdrawable(p_type text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_type in ('commitment_variance', 'expense_repartition', 'invoice_issue', 'invoice_void', 'invoice_writeoff',
                    'lease_change', 'matrix_change', 'member_absence', 'payment', 'payment_terms_change', 'price_negotiation', 'project_time',
                    'quota', 'refund', 'reservation_delete', 'role_change', 'service_charge', 'session_late_check_in',
                    'session_substitute', 'usage_correction', 'usage_record_delete')
      or (p_type in ('member_status_change', 'subscription_change') and not p_payload ? 'change_id');
$function$
