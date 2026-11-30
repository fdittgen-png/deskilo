-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.can_discuss_workspace_application(p_event_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and not public.mcp_is_delegated() and exists (
    select 1 from public.events e join public.workspace_applications applicant on applicant.event_id=e.id
    where e.id=p_event_id and e.type='member_join' and (
      case when applicant.applicant_user_id = auth.uid() then true
           when exists (select 1 from public.workspace_application_messages message
                         where message.event_id=e.id and message.author_user_id=auth.uid()
                           and message.kind in ('accepted','refused')) then true
           else coalesce(public.event_readable(e.workspace_id, e.type, null, null), false)
      end
    ));
$function$
