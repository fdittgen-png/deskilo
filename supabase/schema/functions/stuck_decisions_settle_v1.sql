-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stuck_decisions_settle_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_revision text, p_book boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_done jsonb;
  v_seen jsonb;
  v_event public.events;
begin
  perform public.mcp_require_native();
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or p_book is null then
    raise exception 'not allowed to decide these requests' using errcode = 'DKN01';
  end if;
  -- one decision at a time on what waits for this person
  perform 1 from public.events e
    where e.workspace_id = p_workspace_id and e.subject_member_id = p_member_id and e.status = 'pending'
      and e.type in ('payment', 'service_charge')
    order by e.id for update;
  select p into v_seen from jsonb_array_elements(public.stuck_decisions_json(p_workspace_id, v_me)) p
   where p ->> 'member_id' = p_member_id::text;
  if v_seen is null and exists (
       select 1 from public.stuck_decision_events(p_workspace_id, v_me) s where s.subject_member_id = p_member_id) then
    raise exception 'not allowed to decide these requests' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'stuck_decisions',
    md5(jsonb_build_array(auth.uid(), p_member_id, p_revision, p_book)::text));
  if v_done is not null then return v_done; end if;
  if v_seen is null or v_seen ->> 'revision' is distinct from p_revision then
    raise exception 'what waits for this person changed since it was read' using errcode = 'DK409';
  end if;
  for v_event in
    select e.* from public.events e
      join public.stuck_decision_events(p_workspace_id, v_me) s on s.event_id = e.id
     where s.subject_member_id = p_member_id and s.mine
     order by e.id
  loop
    if not exists (select 1 from public.event_decisions d where d.event_id = v_event.id and d.member_id = v_me) then
      perform public.respond_to_event(v_event.id, p_book);
    elsif p_book then
      update public.events set status = 'confirmed', decided_at = now() where id = v_event.id;
      perform public.event_ledger_entry(v_event);
    else
      update public.events set status = 'rejected', decided_at = now() where id = v_event.id;
    end if;
    if not exists (select 1 from public.events e
                    where e.id = v_event.id and e.status = case when p_book then 'confirmed' else 'rejected' end) then
      raise exception 'what waits for this person changed since it was read' using errcode = 'DK409';
    end if;
  end loop;
  return public.command_request_end(p_workspace_id, p_request_id, (v_seen - 'revision') || jsonb_build_object('booked', p_book));
end
$function$
