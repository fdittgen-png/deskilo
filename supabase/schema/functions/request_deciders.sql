-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_deciders(p_event events)
 RETURNS TABLE(member_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with rule as (
    select coalesce(vp.validator_scope, 'admins') as scope, coalesce(vp.admins_may_validate, true) as admins,
           coalesce(vp.eligible_admin_ids, '{}'::uuid[]) as listed,
           -- a rule for one person that asks for the owner's yes is the owner's to decide: no other yes completes it
           coalesce(vp.owner_required, false) and coalesce(vp.required_count, 1) <= 1 as owner_only
      from (values (1)) one(n)
      left join public.effective_validation_policy(p_event.workspace_id, p_event.type) vp on true),
  -- whoever the rule names, with or without a login: respond_to_event counts them so
  named as (
    select m.id, m.user_id, m.is_owner
      from public.members m cross join rule r
     where m.workspace_id = p_event.workspace_id and m.status = 'active' and m.id <> p_event.actor_member_id
       and (m.is_owner
            or r.scope = 'members'
            or (r.scope = 'listed' and m.id = any(r.listed))
            or (r.scope = 'admins' and m.is_admin and r.admins and (cardinality(r.listed) = 0 or m.id = any(r.listed))))),
  said as (select public.request_subject_decides(p_event) as by_subject)
  -- a decision needs the right to read the request; the owner always decides
  select n.id
    from named n cross join said s cross join rule r
   where n.user_id is not null and (n.is_owner or not r.owner_only)
     and (n.is_owner or public.event_readable_by(n.id, p_event.workspace_id, p_event.type,
            case when p_event.type = 'member_join' then null else p_event.actor_member_id end,
            case when p_event.type = 'member_join' then null else p_event.subject_member_id end))
     -- the person it is about answers for the rule only when it names nobody else
     and (n.id <> p_event.subject_member_id
          or (not s.by_subject and not exists (select 1 from named o where o.id <> p_event.subject_member_id)))
  union
  select m.id
    from public.members m cross join said s
   where s.by_subject and m.id = p_event.subject_member_id and m.workspace_id = p_event.workspace_id
     and m.status = 'active' and m.user_id is not null;
$function$
