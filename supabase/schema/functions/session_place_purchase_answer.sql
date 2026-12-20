-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchase_answer(p_pp session_place_purchases)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('purchase_id', p_pp.id, 'state', p_pp.state, 'booking_id', p_pp.booking_id,
           'session_id', p_pp.session_id, 'hold_until', p_pp.hold_until, 'invoice_id', p_pp.invoice_id,
           'number', (select i.number from public.invoices i where i.id = p_pp.invoice_id),
           'total_minor', p_pp.amount_minor, 'currency', p_pp.currency,
           'product', (select e.product ->> 'name' from public.session_entitlements e where e.id = p_pp.entitlement_id),
           'late_minor', p_pp.late_minor, 'reconcile_state', p_pp.reconcile_state)
$function$
