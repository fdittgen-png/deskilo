-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_carries(p_line uuid, p_payment uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.bank_statement_lines l where l.id = p_line and l.outgoing_payment_id = p_payment)
      or exists (select 1 from public.bank_line_payments b where b.line_id = p_line and b.outgoing_payment_id = p_payment);
$function$
