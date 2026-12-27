-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_taken(p_workspace_id uuid, p_table text, p_rows jsonb)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(x.id) filter (where x.id is not null), '{}')
    from (select public.configuration_row_find(p_workspace_id, p_table, e.value->>'row_key') as id from jsonb_array_elements(p_rows) e) x;
$function$
