-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_is_unmapped(l bank_statement_lines)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.outgoing_payment_id is null and public.bank_line_refunded_cents(l.id) = 0 and public.bank_line_deposited_cents(l.id) = 0
     and not exists (select 1 from public.bank_line_payments b where b.line_id = l.id)
     and not exists (select 1 from public.bank_line_entries_of(l.id));
$function$
