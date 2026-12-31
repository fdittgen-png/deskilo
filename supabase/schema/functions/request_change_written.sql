-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_change_written(p_workspace_id uuid, p_operation text, p_part text, p_written text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('at', r.created_datetime, 'by', r.created_by_user) -- real time: when it was really saved
    from public.purchase_requests r
   where r.workspace_id = p_workspace_id and r.operation = p_operation and r.result -> 'changed' ->> p_part = p_written
   order by r.created_datetime desc limit 1; -- real time: the last one that was sent
$function$
