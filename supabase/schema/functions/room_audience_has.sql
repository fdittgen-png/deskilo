-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_audience_has(p_rental uuid, p_member uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.room_rentals r
                  where r.id = p_rental and r.audience_all
                    and exists (select 1 from public.members m where m.id = p_member and m.status = 'active'))
      or exists (
    select 1 from public.room_rental_audience a
     where a.rental_id = p_rental
       and (a.member_id = p_member
            or a.plan_id = (select m.plan_id from public.members m where m.id = p_member)
            or exists (select 1 from public.workspace_role_members rm
                        where rm.member_id = p_member and rm.role_id = a.role_id)));
$function$
