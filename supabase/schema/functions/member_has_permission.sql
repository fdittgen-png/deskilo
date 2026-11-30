-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_has_permission(p_member_id uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.member_permission_raw(p_member_id, perm)
      or (perm = 'deployToDev' and public.member_permission_raw(p_member_id, 'deployToProd'));
$function$
