-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stuck_decision_events(p_workspace_id uuid, p_me uuid)
 RETURNS TABLE(event_id uuid, subject_member_id uuid, kind text, amount_minor bigint, mine boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.subject_member_id, e.type, coalesce((e.payload ->> 'amount_cents')::bigint, 0),
         exists (select 1 from public.request_deciders(e) d where d.member_id = p_me)
           or public.request_decided_alone(e, p_me)
           or (e.actor_member_id = p_me and coalesce(vp.owner_may_self_validate, false)
               and exists (select 1 from public.members o where o.id = p_me and o.status = 'active' and o.is_owner))
    from public.events e
    join public.members m on m.id = e.subject_member_id and m.user_id is null and m.status <> 'customer'
    left join public.effective_validation_policy(e.workspace_id, e.type) vp on true
   where e.workspace_id = p_workspace_id and e.status = 'pending' and e.type in ('payment', 'service_charge')
     and (public.recorded_event_settles(e)
          or ((select count(*) from public.event_decisions d where d.event_id = e.id and d.decision = 'accept')
                >= greatest(1, vp.required_count)
              and (not vp.owner_required or exists (
                    select 1 from public.event_decisions d join public.members o on o.id = d.member_id
                     where d.event_id = e.id and d.decision = 'accept' and o.is_owner))));
$function$
