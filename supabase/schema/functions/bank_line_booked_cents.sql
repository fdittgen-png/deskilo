-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_booked_cents(l bank_statement_lines)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(case when e.direction = 'own' or (e.direction = 'income') = (l.amount_cents > 0) then e.amount_cents else -e.amount_cents end), 0)::bigint
    from public.bank_line_entries_of(l.id) e;
$function$
