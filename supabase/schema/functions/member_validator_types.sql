-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_validator_types(p_member_id uuid)
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with types as (
    select distinct (regexp_matches(pg_get_constraintdef(c.oid), '''([a-z_]+)''', 'g'))[1] as t
      from pg_constraint c
     where c.conname = 'events_type_check' and c.conrelid = 'public.events'::regclass
  )
  select types.t
    from types
    join public.members m on m.id = p_member_id and m.status = 'active'
   where public.event_type_waits_for_decision(types.t) is true
     and exists (select 1 from public.effective_validation_policy(m.workspace_id, types.t) vp
                  where vp.validator_scope = 'members'
                     or (vp.validator_scope = 'listed' and m.id = any(vp.eligible_admin_ids))
                     or (vp.validator_scope = 'admins' and cardinality(vp.eligible_admin_ids) > 0
                         and m.is_admin and vp.admins_may_validate and m.id = any(vp.eligible_admin_ids)));
$function$
