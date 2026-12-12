-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A listing is for one occurrence. Replacing the teacher or service invalidates publication.
create table public.class_public_workspaces (
  workspace_id uuid primary key references public.workspaces on delete cascade
);
create table public.class_teacher_opt_ins (
  workspace_id uuid not null,
  practitioner_id uuid primary key,
  member_id uuid not null,
  account_id uuid not null references auth.users on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners(workspace_id,id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members(workspace_id,id) on delete cascade
);
create table public.class_listings (
  workspace_id uuid not null,
  session_id uuid primary key,
  practitioner_id uuid not null,
  service_id uuid not null,
  audience text not null check (audience in ('members','registered')),
  foreign key (workspace_id,session_id) references public.sessions(workspace_id,id) on delete cascade
);
-- A local roster key with no login, rights, subscription or active membership.
-- The account link is private and is never exposed in the class directory.
create table public.class_guest_keys (
  workspace_id uuid not null,
  account_id uuid not null references auth.users on delete cascade,
  member_id uuid not null unique,
  primary key (workspace_id,account_id),
  foreign key (workspace_id,member_id) references public.members(workspace_id,id) on delete cascade
);
select public.ensure_system_columns('class_public_workspaces');
select public.ensure_system_columns('class_teacher_opt_ins');
select public.ensure_system_columns('class_listings');
select public.ensure_system_columns('class_guest_keys');
-- Written only by the class commands below (security definer): no client writes them. Those who configure the
-- business read whether it publishes; those who manage its services read the teachers' consent and the listings.
select public.ensure_table_guards('public.class_public_workspaces', array['workspaceSettings'], null);
select public.ensure_table_guards('public.class_teacher_opt_ins', array['manageServices'], null);
select public.ensure_table_guards('public.class_listings', array['manageServices'], null);
-- The guest key links a sign-in account to a roster entry; that link stays private: no client reads it.
select public.ensure_table_guards('public.class_guest_keys', array['manageMembers'], null);
revoke select on public.class_guest_keys from authenticated;

create function public.class_account_v1() returns uuid language plpgsql stable security definer set search_path = public as $$
begin
  if public.mcp_is_delegated() or not exists (select from auth.users u where u.id=auth.uid()
      and u.deleted_at is null and not coalesce(u.is_anonymous,false)) then
    raise exception 'registered account required' using errcode='DKN01';
  end if;
  return auth.uid();
end $$;
revoke execute on function public.class_account_v1() from public, anon, authenticated;

create function public.class_open_v1(s public.sessions) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select from public.class_public_workspaces w
    join public.class_teacher_opt_ins t using(workspace_id)
    join public.session_practitioners p on p.workspace_id=t.workspace_id and p.id=t.practitioner_id and p.member_id=t.member_id
    join public.members m on m.id=t.member_id and m.workspace_id=t.workspace_id and m.user_id=t.account_id
    where w.workspace_id=s.workspace_id and t.practitioner_id=s.practitioner_id and m.status='active' and p.retired_at is null)
$$;
revoke execute on function public.class_open_v1(public.sessions) from public, anon, authenticated;

create function public.class_visible_v1(s public.sessions) returns boolean language sql stable security definer set search_path = public as $$
  select s.state='scheduled' and s.starts_at>now() and public.feature_effective(s.workspace_id,'sessions')
    and exists (select from public.services v where v.id=s.service_id and v.workspace_id=s.workspace_id and v.offered_as='class')
    and exists (select from public.session_practitioners p where p.id=s.practitioner_id and p.retired_at is null)
    and exists (select from public.class_listings l where l.session_id=s.id and l.workspace_id=s.workspace_id
      and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      and (exists (select from public.members m where m.workspace_id=s.workspace_id and m.user_id=auth.uid() and m.status='active')
        or (l.audience='registered' and public.class_open_v1(s)
          and not exists (select from public.members m where m.workspace_id=s.workspace_id and m.user_id=auth.uid()))))
$$;
revoke execute on function public.class_visible_v1(public.sessions) from public, anon, authenticated;

create function public.class_publish_v1(p_workspace uuid,p_kind text,p_id uuid,p_value text)
returns void language plpgsql security definer set search_path = public as $$
declare
  actor uuid := public.class_account_v1();
  s public.sessions;
  teacher public.session_practitioners;
begin
  if not public.feature_effective(p_workspace,'sessions') then raise exception 'disabled' using errcode='DKN01'; end if;
  if p_kind='workspace' and public.has_permission(p_workspace,'workspaceSettings') then
    if p_value='on' then
      insert into public.class_public_workspaces values(p_workspace) on conflict do nothing;
    else
      delete from public.class_public_workspaces where workspace_id=p_workspace;
    end if;
  elsif p_kind='teacher' then
    select p.* into strict teacher from public.session_practitioners p join public.members m on m.id=p.member_id
      where p.workspace_id=p_workspace and p.id=p_id and m.user_id=actor and m.status='active' and p.retired_at is null for update of p;
    delete from public.class_teacher_opt_ins where practitioner_id=p_id;
    if p_value='on' then
      insert into public.class_teacher_opt_ins values(p_workspace,p_id,teacher.member_id,actor);
    end if;
  elsif p_kind='listing' then
    perform public.session_timetable_guard(p_workspace);
    select a.* into strict s from public.sessions a join public.services v on v.id=a.service_id
      where a.workspace_id=p_workspace and a.id=p_id and a.state='scheduled' and a.starts_at>now()
        and v.offered_as='class' for update of a;
    if p_value='registered' and not public.class_open_v1(s) then raise exception 'consent required' using errcode='DKN01'; end if;
    delete from public.class_listings where session_id=p_id;
    if p_value<>'off' then
      insert into public.class_listings values(p_workspace,p_id,s.practitioner_id,s.service_id,p_value);
    end if;
  else
    raise exception 'not permitted' using errcode='DKN01';
  end if;
end $$;

create function public.class_feed_v1(p_workspace uuid default null,p_offset int default 0,p_booking uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  actor uuid := public.class_account_v1();
  result jsonb;
begin
  if p_workspace is not null then perform public.session_timetable_guard(p_workspace); end if;
  select jsonb_build_object(
    'enabled',exists(select from public.class_public_workspaces where workspace_id=p_workspace),
    'configure',p_workspace is not null and public.has_permission(p_workspace,'workspaceSettings'),
    'teachers',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'workspace',w.id,'name',w.name,
        'enabled',exists(select from public.class_teacher_opt_ins t where t.practitioner_id=p.id and t.account_id=actor and t.member_id=m.id)))
      from public.session_practitioners p join public.members m on m.id=p.member_id join public.workspaces w on w.id=p.workspace_id
      where p_booking is null and p_workspace is null and m.user_id=actor and m.status='active' and p.retired_at is null and public.feature_effective(w.id,'sessions')),'[]'),
    'items',coalesce((select jsonb_agg(item order by starts_at,id) from (
      select s.starts_at,s.id,jsonb_build_object('id',s.id,'workspace',s.workspace_id,'name',w.name,'service',v.name,
        'teacher',case when p_workspace is not null or p.public_consent then p.display_name end,
        'start',s.starts_at,'end',s.ends_at,'capacity',s.capacity,'price',s.offered_price_minor,'currency',s.currency,
        'left',greatest(0,s.capacity-(select count(*) from public.session_bookings b where b.session_id=s.id and b.state in ('booked','held','offered'))),
        'booking',mine.id,'deadline',mine.cancel_deadline,'state',mine.state,
        'public',public.class_open_v1(s),'audience',case when p_workspace is not null then coalesce(l.audience,'off') end) item
      from public.sessions s join public.workspaces w on w.id=s.workspace_id join public.services v on v.id=s.service_id
      join public.session_practitioners p on p.id=s.practitioner_id
      left join public.class_listings l on l.session_id=s.id and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      left join lateral (select b.* from public.session_bookings b join public.members m on m.id=b.member_id
        left join public.class_guest_keys g on g.member_id=m.id and m.user_id is null and m.status='exited'
        where b.session_id=s.id and b.state in ('booked','held','offered','waiting') and (m.user_id=actor or g.account_id=actor)
        limit 1) mine on true
      where (p_booking is null or mine.id=p_booking) and s.state='scheduled' and s.starts_at>now() and v.offered_as='class'
        and (s.workspace_id=p_workspace or (p_workspace is null and (public.class_visible_v1(s)
          or (mine.id is not null and public.feature_effective(s.workspace_id,'sessions')))))
      order by s.starts_at,s.id limit 51 offset greatest(0,p_offset)
    ) q),'[]')) into result;
  return result;
end $$;

create function public.class_reserve_v1(p_workspace uuid,p_id uuid,p_cancel uuid default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  actor uuid := public.class_account_v1();
  subject uuid;
  guest uuid;
  s public.sessions;
  b public.session_bookings;
begin
  perform pg_advisory_xact_lock(hashtextextended('class:'||p_workspace::text||actor::text,0));
  select id into subject from public.members where workspace_id=p_workspace and user_id=actor and status='active' for share;
  select g.member_id into guest from public.class_guest_keys g join public.members m on m.id=g.member_id
    where g.workspace_id=p_workspace and g.account_id=actor and m.user_id is null and m.status='exited' for share of m;
  if p_cancel is not null then
    select * into strict b from public.session_bookings where workspace_id=p_workspace and session_id=p_id and id=p_cancel
      and member_id in (subject,guest) and state in ('booked','cancelled');
    if b.member_id=subject and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
    if not exists(select from public.sessions where id=p_id and state='scheduled' and starts_at>now() and public.feature_effective(p_workspace,'sessions'))
      then raise exception 'closed' using errcode='DKO08'; end if;
    perform public.session_cancel_core(p_workspace,gen_random_uuid(),b.id);
    return 'cancelled';
  end if;
  if subject is not null and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
  if not exists(select from public.sessions a where a.workspace_id=p_workspace and a.id=p_id and public.class_visible_v1(a))
    then raise exception 'unavailable' using errcode='DKN01'; end if;
  if subject is null and guest is null then
    insert into public.members(workspace_id,user_id,status,origin,subscription_pct,overage_policy,managed_name)
      values(p_workspace,null,'exited','guest',0,'blocked','Guest '||left(gen_random_uuid()::text,8)) returning id into guest;
    insert into public.class_guest_keys values(p_workspace,actor,guest);
  end if;
  subject := coalesce(subject,guest);
  perform pg_advisory_xact_lock(hashtextextended('session_member:'||subject::text,0));
  select * into strict s from public.sessions where workspace_id=p_workspace and id=p_id for update;
  if not public.class_visible_v1(s) then raise exception 'unavailable' using errcode='DKN01'; end if;
  if exists(select from public.session_bookings where session_id=p_id and member_id in (subject,guest) and state='booked') then return 'booked'; end if;
  b := public.session_book_core(p_workspace,p_id,subject,false);
  return b.state;
end $$;
revoke execute on function public.class_publish_v1(uuid,text,uuid,text) from public, anon;
grant execute on function public.class_publish_v1(uuid,text,uuid,text) to authenticated;
revoke execute on function public.class_feed_v1(uuid,int,uuid) from public, anon;
grant execute on function public.class_feed_v1(uuid,int,uuid) to authenticated;
revoke execute on function public.class_reserve_v1(uuid,uuid,uuid) from public, anon;
grant execute on function public.class_reserve_v1(uuid,uuid,uuid) to authenticated;

-- A guest is no member of the business, and setting_value refuses a person outside it; the booking rules of a class
-- are the business's own, read here for the definer chain only: the booking-rule keys and no other.
create function public.session_rule_setting(p_workspace_id uuid, p_key text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  d public.setting_definitions;
  v jsonb;
  v_n numeric;
begin
  if p_key is null or p_key <> all (array['sessions.booking_opens_days', 'sessions.booking_closes_minutes',
      'sessions.cancel_deadline_hours', 'sessions.late_cancel_cost', 'sessions.no_show_cost', 'sessions.min_participants',
      'sessions.min_participants_check_hours', 'sessions.max_places_per_person', 'sessions.waiting_list',
      'sessions.waiting_promote_until_minutes', 'sessions.offer_hold_minutes']) then
    raise exception 'not a booking rule: %', p_key using errcode = '22023';
  end if;
  select * into d from public.setting_definitions where key = p_key;
  if not found then raise exception 'unknown setting %', p_key; end if;
  if p_workspace_id is not null and 'workspace' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.key = p_key and s.valid_to is null;
  end if;
  if v is null and 'platform' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'platform' and s.key = p_key and s.valid_to is null;
  end if;
  v := coalesce(v, d.default_value);
  if d.type in ('int', 'duration') then
    v_n := (v #>> '{}')::numeric;
    v_n := greatest(v_n, coalesce(d.floor_value, v_n), coalesce(d.min_value, v_n));
    v_n := least(v_n, coalesce(d.max_value, v_n));
    v := to_jsonb(v_n::bigint);
  end if;
  return v;
end;
$fn$;
revoke execute on function public.session_rule_setting(uuid, text) from public, anon, authenticated;

-- restates 1078
create or replace function public.session_booking_rules(p_workspace_id uuid, p_service_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'opens_days', coalesce(s.session_opens_days, (public.session_rule_setting(p_workspace_id, 'sessions.booking_opens_days') #>> '{}')::int),
    'closes_minutes', coalesce(s.session_closes_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.booking_closes_minutes') #>> '{}')::int),
    'cancel_hours', coalesce(s.session_cancel_hours, (public.session_rule_setting(p_workspace_id, 'sessions.cancel_deadline_hours') #>> '{}')::int),
    'late_cost', coalesce(s.session_late_cost, public.session_rule_setting(p_workspace_id, 'sessions.late_cancel_cost') #>> '{}'),
    'no_show_cost', coalesce(s.session_no_show_cost, public.session_rule_setting(p_workspace_id, 'sessions.no_show_cost') #>> '{}'),
    'min_participants', coalesce(s.session_min_participants, (public.session_rule_setting(p_workspace_id, 'sessions.min_participants') #>> '{}')::int),
    'min_check_hours', (public.session_rule_setting(p_workspace_id, 'sessions.min_participants_check_hours') #>> '{}')::int,
    'max_places', coalesce(s.session_max_places, (public.session_rule_setting(p_workspace_id, 'sessions.max_places_per_person') #>> '{}')::int),
    'waiting_list', coalesce(s.session_waiting_list, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_list') #>> '{}')::boolean),
    'promote_until_minutes', coalesce(s.session_promote_until_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_promote_until_minutes') #>> '{}')::int),
    'offer_hold_minutes', (public.session_rule_setting(p_workspace_id, 'sessions.offer_hold_minutes') #>> '{}')::int)
  from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id
$fn$;
revoke execute on function public.session_booking_rules(uuid, uuid) from public, anon, authenticated;

-- Include the caller’s guest bookings in the same paginated calendar, never in the membership CTE.
-- restates 1134
CREATE OR REPLACE FUNCTION public.me_calendar_page(p_me uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_after_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_key text DEFAULT NULL::text, p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_last jsonb;
begin
  with mine as (
    select m.id, m.workspace_id from public.members m
     where m.user_id = p_me and m.status = 'active' and not m.is_kiosk
  ),
  received as (
    select distinct g.workspace_id, g.financial_subject_id from public.billing_access_grants g
     where g.principal_user_id = p_me and g.accepted_at is not null and g.revoked_at is null
       and not exists (select 1 from mine where mine.workspace_id = g.workspace_id)
  ),
  items as (
    select 'booking'::text as kind, r.id, r.workspace_id, true as member, r.starts_at as at, r.ends_at as until,
           coalesce(r.space_label, '') as title, r.status as state, null::integer as amount_minor, null::text as currency,
           null::text as number
      from public.reservations r join mine on mine.id = r.member_id
     where r.status <> 'cancelled' and r.starts_at < p_to and r.ends_at > p_from
    union all
    select 'class', b.id, s.workspace_id, mine.id is not null, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b left join mine on mine.id = b.member_id
      left join public.class_guest_keys g on g.member_id=b.member_id and g.account_id=p_me
        and exists(select from public.members gm where gm.id=g.member_id and gm.user_id is null and gm.status='exited')
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where (mine.id is not null or g.account_id is not null) and b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null
      from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
      join mine on mine.id = p.member_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status <> 'pending' and e.decided_at >= p_from and e.decided_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'invoice', i.id, i.workspace_id, false, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, false, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, false, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
      from public.invoice_reminders rm join public.invoices i on i.id = rm.invoice_id
      join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and rm.sent_at >= p_from and rm.sent_at < p_to
    union all
    -- #4735 M3: the person's own meetings, those they organise and those they were invited to and did not decline; a
    -- meeting called off stays, said so, so that every invitee learns it. A meeting belongs to no business.
    select 'meeting', mt.id, null::uuid, true, mt.starts_at, mt.ends_at, mt.title,
           case when mt.cancelled_at is not null then 'cancelled'
                when mt.organiser = p_me then 'organiser'
                else coalesce(gu.answer, 'pending') end,
           null, null, null
      from public.me_meetings mt
      left join public.me_meeting_guests gu on gu.meeting_id = mt.id and gu.user_id = p_me
     where (mt.organiser = p_me or (gu.user_id is not null and gu.answer <> 'declined'
                                    and not public.account_blocked_between(mt.organiser, p_me)))
       and mt.starts_at < p_to and mt.ends_at > p_from
  ),
  page as (
    select it.*, it.kind || ':' || it.id::text as key from items it
     where p_after_at is null or (it.at, it.kind || ':' || it.id::text) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.kind || ':' || it.id::text
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', coalesce(w.name, ''), 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'day', (p.at at time zone coalesce(w.timezone, 'UTC'))::date) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p left join public.workspaces w on w.id = p.workspace_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$function$;
revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)
  from public, anon, authenticated;

select public.set_deskilo_schema_version(1153);
