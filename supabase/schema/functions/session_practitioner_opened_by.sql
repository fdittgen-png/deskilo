-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_opened_by(p_workspace_id uuid, p_practitioner_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.user_id
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id and m.status in ('active', 'paused')
    join public.account_field_audience a on a.user_id = m.user_id and a.field = 'busy_times' and a.audience = 'chosen_spaces'
    join public.account_field_audience_spaces c on c.user_id = m.user_id and c.field = 'busy_times' and c.workspace_id = p.workspace_id
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.retired_at is null
$function$
