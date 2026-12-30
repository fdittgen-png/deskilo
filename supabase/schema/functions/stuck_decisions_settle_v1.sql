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
  v_ids uuid[] := '{}';
  v_names boolean;
  v_stayed jsonb;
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
  -- a repeated request answers the first outcome, whatever still waits for somebody else
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'stuck_decisions',
    md5(jsonb_build_array(auth.uid(), p_member_id, p_revision, p_book)::text));
  if v_done is not null then return v_done; end if;
  select p into v_seen from jsonb_array_elements(public.stuck_decisions_json(p_workspace_id, v_me)) p
   where p ->> 'member_id' = p_member_id::text;
  if v_seen is null and exists (
       select 1 from public.stuck_decision_events(p_workspace_id, v_me) s where s.subject_member_id = p_member_id) then
    raise exception 'not allowed to decide these requests' using errcode = 'DKN01';
  end if;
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
    elsif p_book and public.request_has_its_yeses(v_event) then
      update public.events set status = 'confirmed', decided_at = public.business_now(p_workspace_id) where id = v_event.id;
      perform public.event_ledger_entry(v_event);
    end if;
    v_ids := v_ids || v_event.id;
  end loop;
  v_names := public.has_permission(p_workspace_id, 'viewDirectory') or public.has_permission(p_workspace_id, 'manageMembers');
  select jsonb_build_object('stayed', count(distinct e.id), 'who', coalesce(jsonb_agg(distinct w.name) filter (where w.name is not null), '[]'::jsonb))
    into v_stayed
    from public.events e
    left join lateral jsonb_array_elements_text(public.request_waits_json(e, v_me, v_names) -> 'who') w(name) on true
   where e.workspace_id = p_workspace_id and e.subject_member_id = p_member_id and e.status = 'pending'
     and e.type in ('payment', 'service_charge')
     and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id);
  return public.command_request_end(p_workspace_id, p_request_id, v_stayed || (
    select jsonb_build_object('member_id', p_member_id, 'booked', p_book,
             'charges', count(*) filter (where e.type = 'service_charge'),
             'charges_minor', coalesce(sum((e.payload ->> 'amount_cents')::bigint) filter (where e.type = 'service_charge'), 0),
             'payments', count(*) filter (where e.type = 'payment'),
             'payments_minor', coalesce(sum((e.payload ->> 'amount_cents')::bigint) filter (where e.type = 'payment'), 0))
      from public.events e where e.id = any(v_ids) and e.status <> 'pending'));
end
$function$
