-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_request_outcome(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.outcome || '{"replayed": true}'::jsonb from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id
     and r.operation in ('join_request', 'join_decide', 'join_withdraw', 'room_reserve', 'room_move', 'room_cancel')
     and r.created_by_user = auth.uid() and r.outcome is not null
$function$
