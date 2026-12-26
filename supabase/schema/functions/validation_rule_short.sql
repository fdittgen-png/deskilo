-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.validation_rule_short(p validation_policies)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with pool as (
    select m.id from public.members m
     where m.workspace_id = p.workspace_id and m.status = 'active'
       and (m.is_owner
            or coalesce(p.validator_scope, 'admins') = 'members'
            or (coalesce(p.validator_scope, 'admins') = 'listed' and m.id = any(p.eligible_admin_ids))
            or (coalesce(p.validator_scope, 'admins') = 'admins' and m.is_admin and p.admins_may_validate
                and (cardinality(p.eligible_admin_ids) = 0 or m.id = any(p.eligible_admin_ids))))
  )
  select p.required_count > (select count(*) from pool)
      or exists (
        select 1 from public.members a
         where a.workspace_id = p.workspace_id and a.status = 'active' and a.user_id is not null and not a.is_kiosk
           and not (a.is_owner and p.required_count <= 1)
           and p.required_count > (select count(*) from pool where pool.id <> a.id)
               + case when a.is_owner and coalesce(p.owner_may_self_validate, false) and not coalesce(p.sequential, false) then 1 else 0 end)
$function$
