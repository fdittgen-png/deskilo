-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_left_since(p_workspace_id uuid, p_day date)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.member_id from public.member_term_changes c
   where c.workspace_id = p_workspace_id and c.kind = 'status' and c.state = 'applied' and c.to_status = 'exited'
     and c.from_status in ('active', 'paused') and c.due_on >= p_day
  union
  -- a day wider than the calendar of any business: whether they were there in a month is asked for each
  select d.member_id from public.client_record_disposals d
   where d.workspace_id = p_workspace_id and d.record_id is null and d.cause = 'membership_erasure'
     and d.disposed_at >= p_day - make_interval(days => 1)
$function$
