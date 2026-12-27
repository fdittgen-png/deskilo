-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_subject_decides(p_event events)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_event.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
     and p_event.actor_member_id <> p_event.subject_member_id
     and exists (select 1 from public.members m
                  where m.id = p_event.subject_member_id and m.user_id is not null and m.status <> 'exited');
$function$
