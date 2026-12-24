-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_decided_alone(p_event events, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     and p_event.actor_member_id = p_member_id
     and exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_event.workspace_id and m.status = 'active' and m.is_owner)
     -- on a side that only ever was a test side the owner is every second person their own request would wait for; the
     -- request was then made there too, so nothing on it has to say when
     and (public.practises_alone(p_event.workspace_id)
          or (coalesce((select vp.required_count from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp), 1) <= 1
              and not exists (select 1 from public.request_deciders(p_event))
              and not (public.request_subject_decides(p_event)
                       and exists (select 1 from public.members m
                                    where m.id = p_event.subject_member_id and m.user_id is not null))));
$function$
