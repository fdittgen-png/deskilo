-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_pairable(l bank_statement_lines)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select l.bank_account_id is not null and l.paired_line_id is null
     and ((l.state = 'open' and public.bank_line_status(l) = 'open' and public.bank_line_is_unmapped(l))
          or (l.state = 'set_aside' and exists (select 1 from public.bank_line_closures c
                                                where c.id = l.closure_id and c.kind = 'own_transfer')));
$function$
