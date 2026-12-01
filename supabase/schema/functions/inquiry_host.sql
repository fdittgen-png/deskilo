-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inquiry_host(p_workspace uuid, p_user uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m
      left join public.member_public_contact c on c.member_id = m.id
     where m.workspace_id = p_workspace and m.user_id = p_user
       and m.status = 'active'
       and (m.is_owner or (m.is_admin and coalesce(c.visible, false))));
$function$
