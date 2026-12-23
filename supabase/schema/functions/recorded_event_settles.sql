-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.recorded_event_settles(p_event events)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_event.type in ('payment', 'service_charge')
     and exists (select 1 from public.members m where m.id = p_event.subject_member_id and m.user_id is null and m.status <> 'customer')
     and (not exists (select 1 from public.effective_validation_policy(p_event.workspace_id, p_event.type))
          or public.request_decided_alone(p_event, p_event.actor_member_id));
$function$
