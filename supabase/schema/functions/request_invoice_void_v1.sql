-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_void_v1(p_invoice_id uuid, p_request_id uuid, p_reason text DEFAULT ''::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.financial_subject_command_v1('invoice_void', p_invoice_id, p_request_id, p_reason, p_goods);
$function$
