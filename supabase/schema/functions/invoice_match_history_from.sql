-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_match_history_from(p_workspace_id uuid)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select h.at from public.invoice_match_history h
      where h.workspace_id = p_workspace_id and h.subject = 'history' and h.op = 'start'),
    (select w.created_datetime from public.workspaces w where w.id = p_workspace_id));
$function$
