-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_file_is_copy(p_workspace_id uuid, p_xml text, p_parsed jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(bool_or(public.einvoice_inbox_same_content(e, p_parsed)
                          and public.einvoice_inbox_differs(e, nullif(p_parsed ->> 'due_date', '')::date, p_xml, null, null, true) = '{}'), true)
    from public.einvoice_inbox_same_number(p_workspace_id, p_parsed, null) e;
$function$
