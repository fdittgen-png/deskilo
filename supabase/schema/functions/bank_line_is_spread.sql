-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_is_spread(l bank_statement_lines)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.amount_cents > 0 and (exists (
    select 1 from public.ledger_entries le where le.id = l.payment_ledger_id and le.amount_cents < l.amount_cents)
    or exists (select 1 from public.bank_line_entries_of(l.id)));
$function$
