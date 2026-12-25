-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statement_counts(p_workspace_id uuid)
 RETURNS TABLE(statement_id uuid, lines bigint, open bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.statement_id, count(*),
         count(*) filter (where x.status in ('open', 'review') or (l.payment_ledger_id is not null and x.left_cents > 0))
    from public.bank_lines_standing(p_workspace_id, '-infinity', 'infinity') x
    join public.bank_statement_lines l on l.id = x.line_id
   group by l.statement_id;
$function$
