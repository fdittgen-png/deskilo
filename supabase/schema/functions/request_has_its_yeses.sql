-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_has_its_yeses(p_event events)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- on a side that only ever was a test side, and so was when the request was made, the owner's own yes is all it needs
  select (public.practises_alone(p_event.workspace_id) and public.request_decided_alone(p_event, p_event.actor_member_id)
          and exists (select 1 from public.event_decisions d
                       where d.event_id = p_event.id and d.decision = 'accept' and d.member_id = p_event.actor_member_id))
      or ((select count(*) from public.event_decisions d where d.event_id = p_event.id and d.decision = 'accept')
           >= greatest(1, coalesce(vp.required_count, 1))
     and (not coalesce(vp.owner_required, false) or exists (
           select 1 from public.event_decisions d join public.members o on o.id = d.member_id
            where d.event_id = p_event.id and d.decision = 'accept' and o.is_owner)))
    from (values (1)) one(n)
    left join public.effective_validation_policy(p_event.workspace_id, p_event.type) vp on true;
$function$
