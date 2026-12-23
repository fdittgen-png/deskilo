-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_refund_v1(p_invoice_id uuid, p_request_id uuid, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_day date DEFAULT NULL::date, p_way text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.financial_subject_command_v1('refund', p_invoice_id, p_request_id, p_note,
    nullif(jsonb_strip_nulls(jsonb_build_object('amount_cents', p_amount_cents, 'day', p_day, 'way', p_way)), '{}'::jsonb));
$function$
