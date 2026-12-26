-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the events without an hour are told to who asks with "whole_days": an app of the last release does not, and gets the answers it had)
--
-- The planned events without an hour stand on the calendar, and an event names the place reserved for it.
--
--   * 'dated' with "whole_days" answers them too, on each day of the business the two moments touch. Recorded time and sales without an hour stay
--     out: they are done, and nobody looks for them on a day to come.
--   * An event may name the booking of a place: 'add' with "reservation" copies its day, hour and length and ignores what was sent beside
--     it. 'entries', 'dated', 'mine' and 'list' answer how the booking stands as "booking"; an app that does not know the field ignores it.
--     A booking is only read here: none is made, changed or cancelled.
--   * The limit of 1,000, "next" and "total" hold for both together; an event without an hour has its place at the begin of its day.

-- audience: all row readers
alter table public.project_entries
 add column reservation uuid references public.reservations(id) on delete set null,
 add constraint project_entries_reservation check (reservation is null or kind in ('Event','Time'));
create unique index project_entries_reservation_once on public.project_entries(reservation,project) where reservation is not null;
comment on column public.project_entries.reservation is 'The booking of a place this event was made of, or the time made of that event; the booking lives on without it.';

create function public.project_booking_times(w uuid, data jsonb)
 returns jsonb language plpgsql stable set search_path to 'public'
as $function$
declare
 r public.reservations;
 manages boolean := public.has_permission(w,'manageReservations');
 zone_name text := (select coalesce(nullif(x.timezone,''),'UTC') from public.workspaces x where x.id=w);
begin
 if data->>'kind' is distinct from 'Event' then perform public.refuse('DKG11', '{"field": "reservation", "reason": "unexpected"}'::jsonb, 'only an event names a booking'); end if;
 if not public.feature_effective(w,'placeBooking') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'places are not booked'); end if;
 if not manages and not public.has_permission(w,'makeReservations') then perform public.refuse('DKN01', '{"reason": "right"}'::jsonb, 'not allowed to book'); end if;
 select * into r from public.reservations x where x.workspace_id=w and x.id=(data->>'reservation')::uuid;
 if r.id is null then perform public.refuse('DKG11', '{"field": "reservation", "reason": "unknown"}'::jsonb, 'unknown booking'); end if;
 if not manages and not exists(select from public.members m where m.id=r.member_id and m.user_id=auth.uid()) then
  perform public.refuse('DKN01', '{"reason": "booking"}'::jsonb, 'not your booking');
 end if;
 if r.status in ('cancelled','released') then perform public.refuse('DKG11', '{"field": "reservation", "reason": "cancelled"}'::jsonb, 'the booking does not stand'); end if;
 if exists(select from public.events v where v.reservation_id=r.id and v.action='created' and v.status='pending') then
  perform public.refuse('DKG11', '{"field": "reservation", "reason": "undecided"}'::jsonb, 'the booking awaits a decision');
 end if;
 return jsonb_build_object('reservation',r.id,'member',r.member_id,'day',(r.starts_at at time zone zone_name)::date,'at_time',r.starts_at,
  'minutes',ceil(extract(epoch from r.ends_at-r.starts_at)/60)::int);
end $function$;
revoke execute on function public.project_booking_times(uuid, jsonb) from public, anon, authenticated;
comment on function public.project_booking_times(uuid, jsonb) is
 'The day, the hour, the length and the member of the booking an event of the projects is made of. Refused unless it stands and is the caller''s own, or the caller manages the bookings.';

create function public.project_entry_booking(w uuid, booking uuid, at_time timestamptz, minutes int)
 returns jsonb language sql stable set search_path to 'public'
as $function$
 -- which booking it is, only to whose it is and to who manages the bookings: everybody else reads that a place is reserved
 select jsonb_build_object('booking',jsonb_build_object('state',r.status,'moved',r.starts_at<>at_time or r.ends_at<>at_time+make_interval(mins => minutes))
   ||case when public.has_permission(w,'manageReservations') or exists(select from public.members m where m.id=r.member_id and m.user_id=auth.uid())
     then jsonb_build_object('id',r.id) else '{}' end)
  from public.reservations r where r.workspace_id=w and r.id=booking
$function$;
revoke execute on function public.project_entry_booking(uuid, uuid, timestamptz, int) from public, anon, authenticated;
comment on function public.project_entry_booking(uuid, uuid, timestamptz, int) is
 'How the booking an entry of the projects names stands, and whether it has other times by now; its id only to whose it is and to who manages the bookings.';

-- restates 1415: 22 of 87 lines change
create or replace function public.project_book_part(w uuid, op text, data jsonb)
 returns jsonb language plpgsql stable set search_path to 'public'
as $function$
declare
 most constant int := 1000;
 longest constant interval := make_interval(days => 400);
 buys boolean := public.has_permission(w,'managePurchases');
 only_project uuid := case when op='entries' then (data->>'project')::uuid end;
 since timestamptz := (data->>'from')::timestamptz;
 until timestamptz := (data->>'to')::timestamptz;
 after jsonb := nullif(data->'after','null');
 zone_name text := (select coalesce(nullif(x.timezone,''),'UTC') from public.workspaces x where x.id=w);
 whole_days boolean := coalesce((data->>'whole_days')::boolean,false);
 first_date date; final_date date;
 last_day date; last_hour timestamptz; last_id uuid;
 page public.project_entries[];
 in_all int;
 states jsonb := '{}';
 next jsonb;
 answer jsonb;
begin
 if op='projects' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'category',a.category,'category_id',a.category_id,
     'customer',a.customer,'starts',a.starts,'ends',a.ends,'hours',a.hours,'budget',a.budget,'lead',a.lead,'supply',a.supply,'vat_rate_id',a.vat_rate_id,
     'revision',a.revision,'closed_on',a.closed_on)||case when buys then jsonb_build_object('cost_budget',a.cost_budget) else '{}' end order by a.starts desc,a.id),'[]')
    from public.freelance_projects a where a.workspace_id=w));
 end if;
 if after is not null then
  -- the place where the part before it ended: a place in the order and no right to read anything
  if jsonb_typeof(after)<>'object' or after->>'id' is null or (op='entries' and after->>'day' is null) or (op='dated' and after->>'at_time' is null) then
   perform public.refuse('DKG11', '{"field": "after", "reason": "invalid"}'::jsonb, 'the place to read on from is not one');
  end if;
  last_day:=(after->>'day')::date; last_hour:=coalesce((after->>'at_time')::timestamptz,'infinity'); last_id:=(after->>'id')::uuid;
 end if;
 if op='entries' then
  if not exists(select from public.freelance_projects a where a.workspace_id=w and a.id=only_project) then
   perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project');
  end if;
  select count(*) into in_all from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys);
  -- an entry without an hour stands after those of its day that have one
  page:=array(select b from public.project_entries b where b.workspace_id=w and b.project=only_project and (b.supplier is null or buys)
    and (after is null or b.day<last_day or (b.day=last_day and (coalesce(b.at_time,'infinity'),b.id)>(last_hour,last_id)))
   order by b.day desc,coalesce(b.at_time,'infinity'),b.id limit most+1);
 else
  if since is null then perform public.refuse('DKG11', '{"field": "from", "reason": "missing"}'::jsonb, 'a begin is required'); end if;
  if until is null then perform public.refuse('DKG11', '{"field": "to", "reason": "missing"}'::jsonb, 'an end is required'); end if;
  if until<=since then perform public.refuse('DKG11', '{"field": "to", "reason": "before_start"}'::jsonb, 'the end lies before the begin'); end if;
  if until>since+longest then perform public.refuse('DKG11', '{"field": "to", "reason": "too_long"}'::jsonb, 'at most 400 days are read at once'); end if;
  -- the days of the business the two moments touch; one that ends at midnight does not touch the day that begins there
  first_date:=(since at time zone zone_name)::date;
  final_date:=((until-make_interval(secs => 0.000001)) at time zone zone_name)::date;
  select (select count(*) from public.project_entries b where b.workspace_id=w and b.at_time>=since and b.at_time<until and (b.supplier is null or buys))
   +(select count(*) from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) into in_all;
  -- an event without an hour has its place at the begin of its day
  page:=array(select d.b from (
     select b,b.at_time as hour from public.project_entries b where b.workspace_id=w and b.at_time>=greatest(since,last_hour) and b.at_time<until
      and (b.supplier is null or buys)
     union all
     select b,b.day::timestamp at time zone zone_name from public.project_entries b where b.workspace_id=w and whole_days and b.kind='Event' and b.at_time is null
      and b.day between first_date and final_date and (b.supplier is null or buys)) d
    where after is null or (d.hour,(d.b).id)>(last_hour,last_id)
   order by d.hour,(d.b).id limit most+1);
 end if;
 if cardinality(page)>most then
  next:=jsonb_build_object('at_time',case when op='dated' then coalesce(page[most].at_time,page[most].day::timestamp at time zone zone_name) else page[most].at_time end,'id',page[most].id)||case when op='entries' then jsonb_build_object('day',page[most].day) else '{}' end;
  page:=page[1:most];
 end if;
 -- looked up by its key, not joined: a planner without figures would go through all states for each entry
 if exists(select from unnest(page) b where b.kind in ('Time','Sale')) then
  select coalesce(jsonb_object_agg(s.entry,s.state),'{}') into states from public.project_entry_state(w,only_project) s;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',b.id,'project',b.project,'kind',b.kind,'label',b.label,'day',b.day,'minutes',b.minutes,'at_time',b.at_time,
    'sell',b.sell,'created_by_user',b.created_by_user,'worker',b.worker,'done_on',b.done_on,'quantity',b.quantity,'unit',b.unit,'item',b.item,'variant',b.variant,
    -- an entry whose line was taken out of its draft names no draft
    'invoice',case when s.state is null or s.state not in ('ready','not_billable') then b.invoice end)
   ||case when s.state is null then '{}' else jsonb_build_object('state',s.state) end
   ||case when buys then jsonb_build_object('supplier',b.supplier,'cost',b.cost,'cost_net',b.cost_net,'bill',b.bill) else '{}' end
   ||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end order by b.ordinality),'[]')
  into answer from unnest(page) with ordinality b cross join lateral (select states->>b.id::text state) s;
 return jsonb_build_object('entries',answer,'next',next,'total',in_all)
  -- what each supplier asked last for an hour, on whatever project: a new time of theirs begins with it
  ||case when buys and op='entries' and after is null then jsonb_build_object('last_costs',(select coalesce(jsonb_object_agg(l.supplier,l.cost_net),'{}')
    from (select distinct on (b.supplier) b.supplier,b.cost_net from public.project_entries b
     where b.workspace_id=w and b.kind='Time' and b.supplier is not null and b.cost_net is not null and b.review is null
     order by b.supplier,b.day desc,coalesce(b.at_time,'infinity'),b.id) l)) else '{}' end;
end $function$;
revoke execute on function public.project_book_part(uuid, text, jsonb) from public, anon, authenticated;
comment on function public.project_book_part(uuid, text, jsonb) is
 'One part of the project book, for project_work_v1: the projects, the entries of one project, or the entries of all projects with an hour between two moments, with "whole_days" together with the planned events without an hour on the days these touch. At most 1,000 entries, with their number in all and the place where the next part begins. Costs, suppliers and their entries only to who manages purchases.';

-- restates 1407: 27 of 139 lines change
create or replace function public.project_member_time(w uuid, op text, data jsonb)
 returns jsonb language plpgsql set search_path to 'public'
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
            'label',x.label,'done_on',x.done_on)||case when x.reservation is null then '{}' else jsonb_build_object('removable',x.created_by_user=me.user_id)||public.project_entry_booking(w,x.reservation,x.at_time,x.minutes) end order by x.day,x.at_time nulls first,x.id),'[]')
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
end $function$;
revoke execute on function public.project_member_time(uuid, text, jsonb) from public, anon, authenticated;

-- restates 1407: 21 of 200 lines change
create or replace function public.project_work_v1(w uuid, op text, data jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
AS $function$
declare
 p public.freelance_projects; n public.freelance_projects;
 seen int := (data->>'expected_revision')::int;
 buys boolean := public.has_permission(w,'managePurchases'); -- asked once, also for a book of thousands of entries
 e public.project_entries; me public.members;
 sid uuid := (data->>'supplier')::uuid;
 wid uuid := (data->>'worker')::uuid;
 employed boolean := exists(select from public.members m where m.workspace_id=w and m.id=wid and m.status='active' and not m.is_kiosk);
 key_id uuid := (data->>'id')::uuid;
 zone_name text; last_day date;
 booked jsonb := '{}'; -- the day, the hour and the length a reserved place gives its event
 state text; -- how far a time or a sale is; other kinds have none
 -- what was sent, and the request it is: an app that lost the answer sends both again. The id of the row alone would not do:
 -- a converted event keeps the id its own 'add' was asked with. A convert names its content too, so somebody who converts
 -- the same event with other values is told that it changed, not that the request is another one.
 content text := md5(data::text);
 asked uuid := case op when 'convert' then md5(op||':'||key_id||':'||content)::uuid else md5(op||':'||key_id)::uuid end;
begin
 -- a member's own time has rules of its own; whoever may invoice goes on below, also when they are on the team, unless they record time
 -- without a word of its price, as the page of a member does: that is their own time like everybody's
 if op in ('mine','submit','withdraw') or (op in ('add','remove') and not public.has_permission(w,'issueInvoices'))
  or (op='add' and data->>'kind'='Time' and not data ?| array['sell','worker','supplier']
   and public.has_permission(w,'recordProjectTime') and public.feature_effective(w,'projectTime')) then
  return public.project_member_time(w,op,data);
 end if;
 me:=public.issuing_member(w);
 if not public.feature_effective(w,'standaloneInvoicing') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'invoicing is off'); end if;
 if op not in ('list','projects','entries','dated','draft','overview') then perform public.command_actor(w,'issueInvoices','standaloneInvoicing'); end if;
 if op in ('create','update') and data ? 'cost_budget' and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('create','add','convert','remove') and key_id is null then
  perform public.refuse('DKG11', '{"field": "id", "reason": "missing"}'::jsonb, 'an id is required');
 end if;
 if op='list' then
  return jsonb_build_object('projects',(select coalesce(jsonb_agg(case when buys then to_jsonb(a)
      else to_jsonb(a)-'cost_budget' end order by starts desc),'[]') from public.freelance_projects a where workspace_id=w),
   -- an entry whose line was taken out of its draft names no draft: an app that knows no state offers it again too
   'entries',(select coalesce(jsonb_agg((case when buys then to_jsonb(b)
      else to_jsonb(b)-'bill'-'cost'-'cost_net'-'supplier' end)-'invoice_line'-'review'-'event'-'reservation'||case when b.reservation is null then '{}' else public.project_entry_booking(w,b.reservation,b.at_time,b.minutes) end||case when s.state is null then '{}'
       when s.state in ('ready','not_billable') then jsonb_build_object('state',s.state,'invoice',null) else jsonb_build_object('state',s.state) end order by day desc,at_time),'[]')
     from public.project_entries b left join public.project_entry_state(w) s on s.entry=b.id where workspace_id=w and (b.supplier is null or buys)
      -- an app that does not ask for them would add these hours up as posted ones
      and (b.review is null or (data->>'states')::boolean)));
 elsif op in ('projects','entries','dated') then
  return public.project_book_part(w,op,data);
 elsif op='overview' then
  return public.project_overview(w,(data->>'project')::uuid);
 elsif op='documents' then -- not for an assistant, who reads none of these documents elsewhere: command_actor refused them above
  return public.project_documents(w,(data->>'project')::uuid);
 elsif op='create' then
  if public.command_request_begin(w,asked,'project_create',content) is not null then return '{"replayed": true}'; end if;
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id,lead,supply,vat_rate_id,cost_budget) values(key_id,w,(data->>'customer')::uuid,data->>'title',nullif(btrim(data->>'category'),''),
   (data->>'starts')::date,(data->>'ends')::date,(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid,
   (data->>'lead')::uuid,data->>'supply',(data->>'vat_rate_id')::uuid,(data->>'cost_budget')::numeric)
   on conflict do nothing;
  if not found then perform public.refuse('DKG30', null, 'this id already holds another project'); end if;
  return public.command_request_end(w,asked,'{}');
 elsif op='update' then
  perform public.standalone_invoice_subject(w,(data->>'customer')::uuid);
  perform public.project_fields_check(w,op,data);
  select * into p from public.freelance_projects where workspace_id=w and id=key_id for update;
  if p.id is null then perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project'); end if;
  -- the project as this save leaves it: what every app sends, and of the newer facts only those that were sent
  n:=p;
  n.customer:=(data->>'customer')::uuid; n.title:=data->>'title'; n.category:=nullif(btrim(data->>'category'),'');
  n.category_id:=nullif(data->>'category_id','')::uuid; n.starts:=(data->>'starts')::date; n.ends:=(data->>'ends')::date;
  n.hours:=(data->>'hours')::numeric; n.budget:=(data->>'budget')::numeric;
  if data ? 'lead' then n.lead:=(data->>'lead')::uuid; end if;
  if data ? 'supply' then n.supply:=data->>'supply'; end if;
  if data ? 'vat_rate_id' then n.vat_rate_id:=(data->>'vat_rate_id')::uuid; end if;
  if data ? 'cost_budget' then n.cost_budget:=(data->>'cost_budget')::numeric; end if;
  if seen<>p.revision then
   -- a category is kept under its name in the list: one that was typed stands there with its id, one that was picked with its label
   if n.category_id=p.category_id or (n.category_id is null and lower(n.category)=lower(btrim(p.category))) then
    n.category_id:=p.category_id; n.category:=p.category;
   end if;
   if p.revision=seen+1 and n is not distinct from p then return jsonb_build_object('replayed',true,'revision',p.revision); end if;
   raise exception 'the project changed' using errcode = 'DK409', detail = '{"reason": "project_changed"}';
  end if;
  update public.freelance_projects set customer=n.customer,title=n.title,category=n.category,category_id=n.category_id,starts=n.starts,ends=n.ends,
   hours=n.hours,budget=n.budget,lead=n.lead,supply=n.supply,vat_rate_id=n.vat_rate_id,cost_budget=n.cost_budget,revision=revision+1
   where id=p.id returning * into p;
  perform public.refuse('DKG11', jsonb_build_object('field','day','reason','outside_project','entries',o.n),
   'entries lie outside the project dates')
   from (select count(*) n from public.project_entries x where x.workspace_id=w and x.project=p.id
    and (x.day<p.starts or x.day>p.ends)) o where o.n>0;
  return case when seen is null then '{}' else jsonb_build_object('revision',p.revision) end;
 end if;
 select * into strict p from public.freelance_projects where workspace_id=w and id=(data->>'project')::uuid for update;
 -- a request that was answered before the project was closed gets its answer again
 if p.closed_on is not null and (op in ('add','convert','rate','invoice','bill') or op='set_billable' and (data->>'billable')::boolean)
   and not exists(select from public.command_request r where r.workspace_id=w and r.request_id=coalesce(asked,(data->>'request_id')::uuid)) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "closed"}'::jsonb, 'the project is closed');
 end if;
 if op in ('close_project','reopen_project') then
  if (p.closed_on is null)=(op='reopen_project') then return '{"replayed": true}'; end if; -- the first day stays
  if op='close_project' then
   last_day:=coalesce((data->>'day')::date,public.workspace_today(w));
   if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
   perform public.refuse('DKG11', jsonb_build_object('field','project','reason','open_work','ready',o.ready,'in_review',o.in_review,'awaiting',o.awaiting), 'work is still to be invoiced')
    from (select count(*) filter (where s.state='ready') ready,count(*) filter (where s.state='in_review') in_review,
      count(*) filter (where s.state='awaiting') awaiting from public.project_entry_state(w,p.id) s) o
    where o.ready+o.in_review+o.awaiting>0;
  end if;
  update public.freelance_projects set closed_on=last_day where id=p.id; -- not a new revision: it is no change of what the form shows
  return '{}';
 end if;
 if op='invoice' then
  return public.project_invoice_entries(w,op,data,p,buys);
 end if;
 if op in ('add','convert') then
  if sid is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
  if public.command_request_begin(w,asked,'project_'||op,content) is not null then return '{"replayed": true}'; end if;
  if op='convert' then
   delete from public.project_entries where workspace_id=w and project=p.id and id=key_id and kind='Event' and supplier is null and data->>'kind'='Time' returning * into e;
   if not found then raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}'; end if;
  end if;
  if op='add' and data->>'reservation' is not null then
   booked:=public.project_booking_times(w,data);
   -- the booking stands on the project already: no second event is made of it
   if exists(select from public.project_entries x where x.project=p.id and x.reservation=(booked->>'reservation')::uuid) then return public.command_request_end(w,asked,'{"replayed": true}'); end if;
  elsif e.reservation is not null then booked:=jsonb_build_object('reservation',e.reservation,'day',e.day,'at_time',e.at_time,'minutes',e.minutes,'member',e.worker); end if;
  data:=data||(booked-'member'); -- what was sent beside a booking counts for nothing
  if sid is not null and not exists(select from public.suppliers where workspace_id=w and id=sid and status='active') then perform public.refuse('DKG11', '{"field": "supplier", "reason": "unknown"}'::jsonb, 'unknown supplier'); end if;
  perform public.project_fields_check(w,op,data);
  -- a worker who left may stay on the time their event becomes
  if wid is not null and wid is distinct from e.worker and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
  if data->>'kind' in ('Time','Event') and sid is null and not data ? 'worker' then wid:=coalesce(e.worker,(booked->>'member')::uuid,case when not me.is_kiosk then me.id end); end if;
  insert into public.project_entries(id,workspace_id,project,kind,label,supplier,worker,day,at_time,minutes,sell,cost,cost_net,quantity,unit,item,variant,reservation)
   values(key_id,w,p.id,data->>'kind',data->>'label',sid,wid,(data->>'day')::date,(data->>'at_time')::timestamptz,
    (data->>'minutes')::int,(data->>'sell')::numeric,(data->>'cost')::numeric,(data->>'cost_net')::numeric,(data->>'quantity')::numeric,
    -- the unit the price was said for stays, also when the item gets another one
    coalesce(nullif(btrim(data->>'unit'),''),(select i.inventory_unit from public.services i where i.workspace_id=w and i.id=(data->>'item')::uuid)),
    (data->>'item')::uuid,(data->>'variant')::uuid,(booked->>'reservation')::uuid)
   on conflict do nothing returning * into e;
  if e.id is null then perform public.refuse('DKG30', null, 'this id already holds another entry'); end if;
  select timezone into strict zone_name from public.workspaces where id=w;
  if e.day<p.starts or e.day>p.ends or (e.at_time at time zone zone_name)::date<>e.day
    or ((e.at_time+make_interval(mins=>e.minutes)-make_interval(secs=>0.000001)) at time zone zone_name)::date>p.ends then
    perform public.refuse('DKG11', '{"field": "day", "reason": "outside_project"}'::jsonb, 'outside the project dates');
  end if;
  return public.command_request_end(w,asked,'{}');
 end if;
 if op='remove' and not exists(select from public.project_entries where workspace_id=w and project=p.id and id=key_id) then
  return '{"replayed": true}'; -- somebody already took it out
 end if;
 select * into strict e from public.project_entries where workspace_id=w and project=p.id and id=key_id for update;
 if e.supplier is not null and not buys then perform public.refuse('DKN01', '{"reason": "purchases"}'::jsonb, 'purchase access required'); end if;
 if op in ('assign','done','reopen') then
  if e.kind<>'Event' then perform public.refuse('DKG11', '{"field": "id", "reason": "not_an_event"}'::jsonb, 'not an event'); end if;
  if op='assign' then
   if not data ? 'worker' then perform public.refuse('DKG11', '{"field": "worker", "reason": "missing"}'::jsonb, 'a worker, or nobody, is required'); end if;
   -- first what stands already: a request sent again finds its own answer, also after the event was done or the member left
   if wid is not distinct from e.worker then return '{"replayed": true}'; end if;
   if e.done_on is not null then perform public.refuse('DKG11', '{"field": "id", "reason": "done"}'::jsonb, 'the event is done'); end if;
   if data ? 'expected_worker' and (data->>'expected_worker')::uuid is distinct from e.worker then
    raise exception 'the event changed' using errcode = 'DK409', detail = '{"reason": "event_changed"}';
   end if;
   if wid is not null and not employed then perform public.refuse('DKG11', '{"field": "worker", "reason": "unknown"}'::jsonb, 'unknown worker'); end if;
   update public.project_entries set worker=wid where id=e.id; return '{}';
  end if;
  last_day:=case when op='done' then coalesce((data->>'day')::date,public.workspace_today(w)) end;
  if last_day>public.workspace_today(w) then perform public.refuse('DKG11', '{"field": "day", "reason": "in_future"}'::jsonb, 'the day is still to come'); end if;
  if (e.done_on is null)=(last_day is null) then return '{"replayed": true}'; end if; -- the first day stays
  update public.project_entries set done_on=last_day where id=e.id; return '{}';
 end if;
 if op='rate' then
  -- what an hour of this member is invoiced at from now on: what they recorded before keeps the price it was recorded with
  if e.kind<>'Partner' or e.worker is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_a_member"}'::jsonb, 'not a member of the team'); end if;
  if not data ? 'sell' then perform public.refuse('DKG11', '{"field": "sell", "reason": "missing"}'::jsonb, 'a rate, or none, is required'); end if;
  perform public.project_fields_check(w,'add',jsonb_build_object('kind','Partner','label','rate','day',e.day,'minutes',1,'worker',e.worker,'sell',data->'sell'));
  if e.sell is not distinct from (data->>'sell')::numeric then return '{"replayed": true}'; end if;
  update public.project_entries set sell=(data->>'sell')::numeric where id=e.id;
  return '{}';
 end if;
 if op in ('remove','set_billable','bill') then state:=(select s.state from public.project_entry_state(w,p.id) s where s.entry=e.id); end if;
 -- time that nobody accepted is not work of the project yet; the member's returned time may only be taken out
 if state='awaiting' or (state='returned' and op<>'remove') then
  perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the time was not accepted');
 end if;
 if op='set_billable' then
  if state is null then perform public.refuse('DKG11', '{"field": "id", "reason": "not_billable_kind"}'::jsonb, 'only time and sales are invoiced'); end if;
  if data->>'billable' is null then perform public.refuse('DKG11', '{"field": "billable", "reason": "missing"}'::jsonb, 'billable or not is required'); end if;
  if e.billable=(data->>'billable')::boolean then return '{"replayed": true}'; end if;
  if state in ('in_review','invoiced') then perform public.refuse('DKG11', jsonb_build_object('field','id','reason','not_ready','state',state), 'the work is on an invoice or its draft'); end if;
  update public.project_entries set billable=not e.billable where id=e.id; return '{}';
 end if;
 if op='remove' and e.bill is null and coalesce(state,'ready') in ('ready','not_billable','returned') then
  delete from public.project_entries where id=e.id; return '{}';
 end if;
 if op='draft' and e.invoice is not null then
  return public.project_draft_answer(w,e.invoice);
 end if;
 if op is distinct from 'bill' or e.kind not in ('Time','Sale','Purchase') then perform public.refuse('DKG11', '{"field": "op", "reason": "invalid"}'::jsonb, 'invalid project action'); end if;
 return public.project_invoice_entries(w,op,data,p,buys);
end $function$;
revoke execute on function public.project_work_v1(uuid, text, jsonb) from public, anon;

select public.set_deskilo_schema_version(1418);
