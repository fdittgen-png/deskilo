-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_fees_for(p_rental uuid, p_member uuid)
 RETURNS TABLE(unit text, fee_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (f.unit) f.unit, f.fee_cents
    from public.room_rental_fees f
   where f.rental_id = p_rental
     and (f.member_id = p_member
          or f.plan_id = (select m.plan_id from public.members m where m.id = p_member)
          or exists (select 1 from public.workspace_role_members rm
                      where rm.member_id = p_member and rm.role_id = f.role_id)
          or num_nonnulls(f.member_id, f.plan_id, f.role_id) = 0)
   order by f.unit, (f.member_id is not null) desc, (f.role_id is not null) desc,
            (f.plan_id is not null) desc;
$function$
