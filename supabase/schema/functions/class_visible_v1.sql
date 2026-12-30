-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_visible_v1(s sessions)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.state='scheduled' and s.starts_at>public.business_now(s.workspace_id) and public.feature_effective(s.workspace_id,'sessions')
    and exists (select from public.services v where v.id=s.service_id and v.workspace_id=s.workspace_id and v.offered_as='class')
    and exists (select from public.session_practitioners p where p.id=s.practitioner_id and p.retired_at is null)
    and exists (select from public.class_listings l where l.session_id=s.id and l.workspace_id=s.workspace_id
      and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      and (exists (select from public.members m where m.workspace_id=s.workspace_id and m.user_id=auth.uid() and m.status='active')
        or (l.audience='registered' and public.class_open_v1(s)
          and not exists (select from public.members m where m.workspace_id=s.workspace_id and m.user_id=auth.uid()))))
$function$
