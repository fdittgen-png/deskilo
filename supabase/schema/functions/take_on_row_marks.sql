-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_row_marks(p_row take_on_rows)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_agg(e order by n)
                     from public.take_on_row_remarks x, jsonb_array_elements(x.remarks) with ordinality y(e, n)
                    where x.row_id = p_row.id and x.reader_id = auth.uid()
                      and public.person_record_named(x.workspace_id, e ->> 'kind', (e ->> 'record_id')::uuid) is not null),
                  p_row.remarks, '[]'::jsonb);
$function$
