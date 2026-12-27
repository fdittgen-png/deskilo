-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_marked_lines(p_batch uuid)
 RETURNS SETOF integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.line from public.take_on_rows r
   where r.batch_id = p_batch
     and (r.remarks <> '[]'::jsonb or (exists (select 1 from public.take_on_row_remarks x where x.row_id = r.id and x.reader_id = auth.uid())
                                       and public.take_on_row_marks(r) <> '[]'::jsonb));
$function$
