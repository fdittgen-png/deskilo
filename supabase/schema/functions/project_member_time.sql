-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_member_time(w uuid, op text, data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  me public.members; p public.freelance_projects;
  was public.project_entries; e public.project_entries;
  key_id uuid := (data->>'id')::uuid;
  asked uuid := md5('add:'||key_id)::uuid; -- the request an issuer's add would be
  booked jsonb;
  zone_name text := (select coalesce(nullif(timezone,''),'UTC') from public.workspaces where id=w);
begin
  select * into me from public.members m where m.workspace_id=w and m.user_id=auth.uid() and m.status='active';
  if me.id is null or me.is_kiosk or not public.has_permission(w,'recordProjectTime') or (op<>'mine' and public.mcp_is_delegated()) then
    perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to record time');
  end if;
  if not public.feature_effective(w,'standaloneInvoicing') or not public.feature_effective(w,'projectTime') then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'members'' time is off');
  end if;
  if op='mine' then
    return (with team as materialized (
        select x.* from public.freelance_projects x where x.workspace_id=w
          and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id))
      select jsonb_build_object(
        'projects',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'starts',t.starts,'ends',t.ends,'closed_on',t.closed_on)
          order by t.starts desc,t.id),'[]') from team t),
        'entries',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'state',coalesce(x.review,'posted'),
            'reason',case when x.review='returned' then (select d.reason from public.event_decisions d where d.event_id=x.event and d.reason is not null limit 1) end)
          order by x.day desc,x.at_time,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Time' and x.worker=me.id),
        'events',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'project',x.project,'day',x.day,'at_time',x.at_time,'minutes',x.minutes,
            'label',x.label,'place',x.place,'done_on',x.done_on)||case when x.reservation is null then '{}' else jsonb_build_object('removable',x.created_by_user=me.user_id)||public.project_entry_booking(w,x.reservation,x.at_time,x.minutes) end order by x.day,x.at_time nulls first,x.id),'[]')
          from public.project_entries x where x.workspace_id=w and x.kind='Event' and x.worker=me.id and x.project in (select t.id from team t))));
  end if;
  if key_id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required'); end if;
  select * into was from public.project_entries x
   where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Time' and x.worker=me.id;
  if op='remove' and was.id is null then
    -- an event they reserved a place for is theirs to take out again; the booking stays
    delete from public.project_entries x where x.workspace_id=w and x.project=(data->>'project')::uuid and x.id=key_id and x.kind='Event'
      and x.worker=me.id and x.reservation is not null and x.created_by_user=me.user_id;
    if found then return '{}'; end if;
  end if;
  -- what is theirs stays theirs to take back or out after they left the team; everything else asks for the team, and a project that is
  -- not theirs answers as one that does not exist
  if was.id is null or op in ('add','submit') then
    select * into p from public.freelance_projects x where x.workspace_id=w and x.id=(data->>'project')::uuid
      and exists(select from public.project_entries t where t.workspace_id=w and t.project=x.id and t.kind='Partner' and t.worker=me.id) for update;
    if p.id is null then perform public.refuse('DKN01', '{"reason": "team"}'::jsonb, 'not on the team of this project'); end if;
  end if;
  if op='withdraw' and was.review='awaiting' then
    -- without a lock on the entry: a decision takes the request first and the entry after it, and so does this
    if exists(select from public.events x where x.id=was.event and x.status='pending') then
      perform public.withdraw_event_v1(w,md5('withdraw:'||was.event)::uuid,was.event);
    else -- the request is gone, and with it everybody who could decide it
      update public.project_entries set review='returned' where id=was.id and event is not distinct from was.event and review='awaiting';
    end if;
    return '{}';
  end if;
  if op='add' and data->>'kind'='Event' and data->>'reservation' is not null then
    -- a place they reserved for themselves becomes an event of the project; a member plans nothing else there
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    booked:=public.project_booking_times(w,data);
    if (booked->>'member')::uuid is distinct from me.id then perform public.refuse('DKN01', '{"reason": "booking"}'::jsonb, 'not your booking'); end if;
    if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
    if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
    perform public.project_fields_check(w,'add',jsonb_build_object('kind','Event','label',data->>'label','worker',me.id)||(booked-'member'));
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,reservation)
      values(key_id,w,p.id,'Event',data->>'label',me.id,(booked->>'day')::date,(booked->>'at_time')::timestamptz,(booked->>'minutes')::int,(booked->>'reservation')::uuid)
      on conflict do nothing returning * into e;
    if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
    if e.day<p.starts or e.day>p.ends or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
      perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
    end if;
    return public.command_request_end(w,asked,'{}');
  end if;
  if op='add' then
    if data->>'kind' is distinct from 'Time' then perform public.refuse('DKG11', '{"field": "kind", "reason": "unexpected"}'::jsonb, 'a member records time'); end if;
    if public.command_request_begin(w,asked,'project_add',md5(data::text)) is not null then return '{"replayed": true}'; end if;
    e.id:=key_id; e.workspace_id:=w; e.project:=p.id; e.kind:='Time'; e.worker:=me.id;
    e.sell:=(select t.sell from public.project_entries t where t.workspace_id=w and t.project=p.id and t.kind='Partner' and t.worker=me.id
      order by t.sell is null,t.created_datetime desc,t.id limit 1);
    -- the member is told that something is missing on the team, never what
    if e.sell is null then perform public.refuse('DKG11', '{"field": "team", "reason": "no_rate"}'::jsonb, 'the team row has no rate yet'); end if;
  else
    if was.id is null and op='remove' and not exists(select from public.project_entries x where x.workspace_id=w and x.project=p.id and x.id=key_id) then
      return '{"replayed": true}'; -- it is out already
    end if;
    select * into e from public.project_entries x where x.id=was.id for update;
    if e.id is null then perform public.refuse('DKG11', '{"field": "id", "reason": "unknown"}'::jsonb, 'no time of yours'); end if;
    was:=e;
  end if;
  if op in ('add','submit') then
    if data ? 'label' then e.label:=data->>'label'; end if;
    if data ? 'day' then e.day:=(data->>'day')::date; end if;
    if data ? 'at_time' then e.at_time:=(data->>'at_time')::timestamptz; end if;
    if data ? 'minutes' then e.minutes:=(data->>'minutes')::int; end if;
    -- the first answer was lost: what is sent stands already
    if op='submit' and e.review is distinct from 'returned' and e is not distinct from was then return '{"replayed": true}'; end if;
  end if;
  if op in ('submit','remove','withdraw') and e.review is null then
    perform public.refuse('DKG11', '{"field": "id", "reason": "posted"}'::jsonb, 'the time was accepted');
  elsif op in ('submit','remove') and e.review='awaiting' then
    perform public.refuse('DKG11', '{"field": "id", "reason": "not_ready", "state": "awaiting"}'::jsonb, 'the time awaits a decision: take it back first');
  elsif op='withdraw' then
    return '{"replayed": true}'; -- it is back already
  elsif op='remove' then
    delete from public.project_entries where id=e.id;
    return '{}';
  end if;
  if p.closed_on is not null then perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Time','label',e.label,'day',e.day,'minutes',e.minutes,'sell',e.sell,'worker',me.id));
  if e.minutes>1440 then perform public.refuse('DKG11', '{"field": "minutes", "reason": "too_large"}'::jsonb, 'a day has 24 hours'); end if;
  if e.day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  e.review:=null;
  e.event:=null;
  if (public.setting_value(w,'project.member_time_review')#>>'{}')::boolean then
    e.review:='awaiting';
    e.event:=gen_random_uuid();
  end if;
  if op='add' then
    insert into public.project_entries(id,workspace_id,project,kind,label,worker,day,at_time,minutes,sell,review,event)
      values(e.id,w,p.id,'Time',e.label,me.id,e.day,e.at_time,e.minutes,e.sell,e.review,e.event) on conflict do nothing;
    if not found then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  else
    update public.project_entries set label=e.label,day=e.day,at_time=e.at_time,minutes=e.minutes,review=e.review,event=e.event where id=e.id;
  end if;
  if e.event is not null then
    -- 'submitted' expires after seven days; what is 'created' would be accepted by then
    insert into public.events(id,workspace_id,type,action,actor_member_id,subject_member_id,payload,status)
      values(e.event,w,'project_time','submitted',me.id,me.id,jsonb_build_object('project_id',p.id,'project',p.title,'entry_id',e.id,
        'day',e.day,'minutes',e.minutes,'description',e.label),'pending');
  end if;
  return case when op='add' then public.command_request_end(w,asked,'{}') else '{}' end;
end $function$
