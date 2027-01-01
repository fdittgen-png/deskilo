-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_not_waiting(p_workspace_id uuid, p_type text, p_subject uuid, p_content jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid := (select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
  v_event uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('request_waits:' || p_type || ':' || v_actor::text, 0));
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace_id and e.type = p_type and e.status = 'pending' and e.actor_member_id = v_actor
     and e.subject_member_id is not distinct from p_subject and e.payload @> p_content
   limit 1;
  if v_event is not null then
    raise exception 'the same request already waits for a decision' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'already_waiting', 'event_id', v_event)::text;
  end if;
end
$function$
