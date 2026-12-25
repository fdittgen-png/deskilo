-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_costs(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(entry_id uuid, line_id uuid, dated date, category text, currency text, note text, cost bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.line_id, e.entry_day, e.category, l.currency, e.note, e.net_cents + e.tax_cents - e.deductible_cents
    from public.bank_line_entries e join public.bank_statement_lines l on l.id = e.line_id
   where e.workspace_id = p_workspace_id and e.direction = 'cost' and e.undoes_entry_id is null
     and e.entry_day between p_from and p_to
     and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id);
$function$
