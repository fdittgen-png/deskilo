-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_returnable(l bank_statement_lines)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select l.amount_cents < 0 and l.bank_account_id is not null and l.state = 'open'
     and l.paired_line_id is null and l.invoice_id is null and l.closure_id is null
     and not exists (select 1 from public.bank_line_entries e
                      where e.line_id = l.id and e.undoes_entry_id is null
                        and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id));
$function$
