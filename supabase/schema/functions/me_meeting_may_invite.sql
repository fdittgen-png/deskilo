-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_may_invite(p_organiser uuid, p_guest uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_guest is not null and p_organiser is not null and p_guest <> p_organiser
     and exists (select 1 from public.members a join public.members b on b.workspace_id = a.workspace_id
                  where a.user_id = p_organiser and b.user_id = p_guest
                    and a.status in ('active', 'paused') and b.status in ('active', 'paused')
                    and not a.is_kiosk and not b.is_kiosk)
     and public.account_field_visible_to(p_guest, 'reachability', p_organiser)
     and public.account_field_visible_to(p_guest, 'identity', p_organiser);
$function$
