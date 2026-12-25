-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_entries_of(p_line_id uuid)
 RETURNS SETOF bank_line_entries
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 1
 SET search_path TO 'public'
AS $function$
  select e.* from public.bank_line_entries e
   where e.line_id = p_line_id and e.undoes_entry_id is null
     and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id);
$function$
