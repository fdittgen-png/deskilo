-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_receipts_of(l bank_statement_lines)
 RETURNS TABLE(ledger_id uuid, is_first boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 1
 SET search_path TO 'public'
AS $function$
  select l.payment_ledger_id, true where l.payment_ledger_id is not null
  union all
  select r.payment_ledger_id, false from public.bank_line_receipts r where r.line_id = l.id;
$function$
