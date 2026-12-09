-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables nobody reads directly; seven new functions; the calendar reader, its feed and the personal export
-- restated)
--
-- #4735 M3 -- the person's own meetings, with people of other businesses, within what each of them allows.
--   * A meeting (`me_meetings`) is the person's: a title, a time within a week, a place or an https link, a note. It
--     belongs to their account and to no business, and carries nothing of one.
--   * Whom they may invite (`me_meeting_may_invite`): someone they share a business with, who lets them reach them and
--     see their name (`account_field_visible_to`, the person's own settings; a block either way removes both). Anyone
--     else is never found, and is refused in the same words as someone who does not exist.
--   * Each guest (`me_meeting_guests`) sees the meeting in their own calendar and accepts or declines it. What a guest
--     sees of the other guests is what each of them lets them see of their name; the others are a number. The
--     organiser sees every guest and their answer.
--   * A new time asks every guest again; a meeting called off stays in every guest's calendar, said so. The calendar
--     address (the feed) carries only the meetings the person arranged or accepted.
--   * Each save asks every guest again: one who since stopped allowing it leaves the meeting unannounced. A guest who
--     blocked the organiser no longer sees it. A new meeting starts from now on; an organiser holds at most 200 meetings
--     to come, and a guest at most 20 open invitations from one organiser.
--   * `me_meeting_invitable_v1`, `me_meeting_save_v1`, `me_meeting_cancel_v1`, `me_meeting_answer_v1`, `me_meeting_v1`:
--     the person signed in only, never an assistant. A meeting the caller neither arranged nor was invited to is
--     "no such meeting", as one that does not exist.
--   * The person's own export carries the meetings they arranged and the invitations they received.

-- ── the meetings: the person's own, of no business
create table if not exists public.me_meetings (
  id uuid primary key default gen_random_uuid(),
  organiser uuid not null references auth.users (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  place text not null default '' check (char_length(place) <= 200),
  link text not null default '' check (link = '' or (link ~ '^https://' and char_length(link) <= 500)),
  note text not null default '' check (char_length(note) <= 2000),
  cancelled_at timestamptz,
  check (ends_at > starts_at and ends_at - starts_at <= make_interval(days => 7))
);
select public.ensure_system_columns('me_meetings');
select public.ensure_table_guards('public.me_meetings', null, null);
create index if not exists me_meetings_organiser_time on public.me_meetings (organiser, starts_at);

create table if not exists public.me_meeting_guests (
  meeting_id uuid not null references public.me_meetings (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  answer text not null default 'pending' check (answer in ('pending', 'accepted', 'declined')),
  answered_at timestamptz,
  primary key (meeting_id, user_id)
);
select public.ensure_system_columns('me_meeting_guests');
select public.ensure_table_guards('public.me_meeting_guests', null, null);
create index if not exists me_meeting_guests_user on public.me_meeting_guests (user_id);

-- The caller, signed in and acting for themself (never an assistant), or a refusal.
create or replace function public.me_meeting_caller()
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'sign in to arrange a meeting' using errcode = 'DKN01', detail = 'not_signed_in';
  end if;
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not arrange the person''s meetings' using errcode = 'DKN01', detail = 'assistant';
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.me_meeting_caller() from public, anon, authenticated;

-- Whether [p_organiser] may invite [p_guest]: someone else, with whom they share a business (both active or paused
-- there), who lets the organiser reach them and see their name (account_field_visible_to: the person's own settings,
-- and a block either way removes both). Anyone else is never found.
create or replace function public.me_meeting_may_invite(p_organiser uuid, p_guest uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_guest is not null and p_organiser is not null and p_guest <> p_organiser
     and exists (select 1 from public.members a join public.members b on b.workspace_id = a.workspace_id
                  where a.user_id = p_organiser and b.user_id = p_guest
                    and a.status in ('active', 'paused') and b.status in ('active', 'paused')
                    and not a.is_kiosk and not b.is_kiosk)
     and public.account_field_visible_to(p_guest, 'reachability', p_organiser)
     and public.account_field_visible_to(p_guest, 'identity', p_organiser);
$fn$;
revoke execute on function public.me_meeting_may_invite(uuid, uuid) from public, anon, authenticated;

-- A person's name as a meeting shows it.
create or replace function public.me_meeting_name(p_user uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce(nullif(public.profile_person_name(p), ''), nullif(btrim(p.display_name), ''), '')
    from public.profiles p where p.id = p_user;
$fn$;
revoke execute on function public.me_meeting_name(uuid) from public, anon, authenticated;

-- The people the caller may invite whose name holds [p_query], at most 50.
create or replace function public.me_meeting_invitable_v1(p_query text default '')
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name) order by x.name, x.id) from (
    select distinct b.user_id as id, public.me_meeting_name(b.user_id) as name
      from public.members a join public.members b on b.workspace_id = a.workspace_id
     where a.user_id = v_me and a.status in ('active', 'paused') and not a.is_kiosk
       and b.status in ('active', 'paused') and not b.is_kiosk
       and b.user_id is not null and b.user_id <> v_me
       and public.me_meeting_may_invite(v_me, b.user_id)
       and public.me_meeting_name(b.user_id) ilike '%' || coalesce(btrim(p_query), '') || '%'
     order by 2, 1
     limit 50) x), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.me_meeting_invitable_v1(text) from public, anon;
grant execute on function public.me_meeting_invitable_v1(text) to authenticated;

-- A meeting made, or changed by its organiser. A guest added must be one the organiser may invite; one who may not and
-- one who does not exist are refused in the same words. A new time asks every guest again.
create or replace function public.me_meeting_save_v1(p_meeting uuid, p_title text, p_starts_at timestamptz,
                                                     p_ends_at timestamptz, p_place text, p_link text, p_note text,
                                                     p_guests uuid[])
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
  v_row public.me_meetings;
  v_guests uuid[] := coalesce((select array_agg(distinct g) from unnest(p_guests) g where g is not null), '{}');
  v_new uuid;
begin
  if char_length(btrim(coalesce(p_title, ''))) not between 1 and 200
     or p_starts_at is null or p_ends_at is null or p_ends_at <= p_starts_at
     or p_ends_at - p_starts_at > make_interval(days => 7)
     or char_length(coalesce(p_place, '')) > 200 or char_length(coalesce(p_note, '')) > 2000
     or (coalesce(p_link, '') <> '' and (p_link !~ '^https://' or char_length(p_link) > 500))
     or cardinality(v_guests) > 50 then
    raise exception 'a meeting has a title, ends after it starts within a week, and at most 50 guests'
      using errcode = 'DKN02', detail = 'meeting_fields';
  end if;
  -- one save of an organiser at a time: the counts below hold against parallel saves
  perform pg_advisory_xact_lock(hashtextextended('me_meeting:' || v_me::text, 0));
  if p_meeting is not null then
    select * into v_row from public.me_meetings m
     where m.id = p_meeting and m.organiser = v_me and m.cancelled_at is null for update;
    if not found then
      raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
    end if;
  end if;
  -- a meeting is set from now on, and ends after now: a new one, and a moved one (one left at its times keeps them,
  -- even once past)
  if (p_meeting is null or p_starts_at <> v_row.starts_at or p_ends_at <> v_row.ends_at)
     and (p_starts_at < now() - make_interval(hours => 1) or p_ends_at <= now()) then
    raise exception 'a meeting starts from now on' using errcode = 'DKN02', detail = 'meeting_past';
  end if;
  -- at most 200 to come, those called off among them until they end: counted for a new meeting and for one that
  -- ended and is set again
  if (p_meeting is null or v_row.ends_at <= now())
     and (select count(*) from public.me_meetings m
           where m.organiser = v_me and m.ends_at > now()) >= 200 then
    raise exception 'at most 200 meetings to come' using errcode = 'DKN02', detail = 'meeting_count';
  end if;
  -- every guest, new or kept, is asked again: someone who since stopped allowing it leaves the meeting unannounced; a
  -- new one who does not allow it is refused, in the same words as someone who does not exist
  v_guests := coalesce((select array_agg(g) from unnest(v_guests) g
                         where public.me_meeting_may_invite(v_me, g)
                            or not exists (select 1 from public.me_meeting_guests k
                                            where k.meeting_id = p_meeting and k.user_id = g)), '{}');
  foreach v_new in array v_guests loop
    if not public.me_meeting_may_invite(v_me, v_new) then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = 'guest_unavailable';
    end if;
    -- a guest holds at most 20 open invitations from one organiser, those called off among them until they end
    if (select count(*) from public.me_meeting_guests k join public.me_meetings m on m.id = k.meeting_id
         where k.user_id = v_new and m.organiser = v_me and k.answer = 'pending'
           and m.ends_at > now() and m.id is distinct from p_meeting) >= 20 then
      raise exception 'this person cannot be invited' using errcode = 'DKN03', detail = 'guest_unavailable';
    end if;
  end loop;
  if p_meeting is null then
    insert into public.me_meetings (organiser, title, starts_at, ends_at, place, link, note)
    values (v_me, btrim(p_title), p_starts_at, p_ends_at, coalesce(p_place, ''), coalesce(p_link, ''),
            coalesce(p_note, ''))
    returning * into v_row;
  else
    update public.me_meetings m
       set title = btrim(p_title), starts_at = p_starts_at, ends_at = p_ends_at, place = coalesce(p_place, ''),
           link = coalesce(p_link, ''), note = coalesce(p_note, '')
     where m.id = v_row.id;
    if (v_row.starts_at, v_row.ends_at) is distinct from (p_starts_at, p_ends_at) then
      update public.me_meeting_guests g set answer = 'pending', answered_at = null where g.meeting_id = v_row.id;
    end if;
    delete from public.me_meeting_guests g where g.meeting_id = v_row.id and g.user_id <> all (v_guests);
  end if;
  insert into public.me_meeting_guests (meeting_id, user_id)
  select v_row.id, g from unnest(v_guests) g
  on conflict (meeting_id, user_id) do nothing;
  return jsonb_build_object('id', v_row.id);
end;
$fn$;
revoke execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[])
  from public, anon;
grant execute on function public.me_meeting_save_v1(uuid, text, timestamptz, timestamptz, text, text, text, uuid[])
  to authenticated;

-- The organiser calls a meeting off: it stays in every guest's calendar, said so.
create or replace function public.me_meeting_cancel_v1(p_meeting uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
begin
  update public.me_meetings m set cancelled_at = now()
   where m.id = p_meeting and m.organiser = v_me and m.cancelled_at is null;
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'cancelled', true);
end;
$fn$;
revoke execute on function public.me_meeting_cancel_v1(uuid) from public, anon;
grant execute on function public.me_meeting_cancel_v1(uuid) to authenticated;

-- A guest accepts or declines a meeting that stands, and declines one called off to take it out of their calendar.
create or replace function public.me_meeting_answer_v1(p_meeting uuid, p_answer text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
begin
  if p_answer is null or p_answer not in ('accepted', 'declined') then
    raise exception 'a guest accepts or declines' using errcode = 'DKN02', detail = 'meeting_answer';
  end if;
  update public.me_meeting_guests g set answer = p_answer, answered_at = now()
   where g.meeting_id = p_meeting and g.user_id = v_me
     and exists (select 1 from public.me_meetings m where m.id = g.meeting_id
                   and (m.cancelled_at is null or p_answer = 'declined')
                   and not public.account_blocked_between(m.organiser, v_me));
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'answer', p_answer);
end;
$fn$;
revoke execute on function public.me_meeting_answer_v1(uuid, text) from public, anon;
grant execute on function public.me_meeting_answer_v1(uuid, text) to authenticated;

-- A meeting as the caller may see it: its organiser sees every guest and their answer; a guest sees the organiser, their
-- own answer, and each other guest only where that guest lets them see their name, the rest as a number. Anyone else
-- is told there is no such meeting, in the same words as a meeting that does not exist.
create or replace function public.me_meeting_v1(p_meeting uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.me_meeting_caller();
  v_row public.me_meetings;
  v_mine boolean;
  v_answer text;
begin
  select * into v_row from public.me_meetings m where m.id = p_meeting;
  if found then
    v_mine := v_row.organiser = v_me;
    select g.answer into v_answer from public.me_meeting_guests g where g.meeting_id = v_row.id and g.user_id = v_me;
  end if;
  if v_row.id is null or not (v_mine or (v_answer is not null
                                          and not public.account_blocked_between(v_row.organiser, v_me))) then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object(
    'id', v_row.id, 'title', v_row.title, 'starts_at', v_row.starts_at, 'ends_at', v_row.ends_at,
    'place', v_row.place, 'link', v_row.link, 'note', v_row.note, 'cancelled', v_row.cancelled_at is not null,
    'mine', v_mine, 'organiser', public.me_meeting_name(v_row.organiser), 'answer', v_answer,
    'guests', case when v_mine then
        (select coalesce(jsonb_agg(jsonb_build_object('id', g.user_id, 'name', public.me_meeting_name(g.user_id),
                                                      'answer', g.answer) order by public.me_meeting_name(g.user_id)),
                         '[]'::jsonb)
           from public.me_meeting_guests g where g.meeting_id = v_row.id
            and public.account_field_visible_to(g.user_id, 'identity', v_me))
      else
        (select coalesce(jsonb_agg(jsonb_build_object('name', public.me_meeting_name(g.user_id))
                                   order by public.me_meeting_name(g.user_id)), '[]'::jsonb)
           from public.me_meeting_guests g
          where g.meeting_id = v_row.id and g.user_id <> v_me
            and public.account_field_visible_to(g.user_id, 'identity', v_me))
      end,
    'other_guests', case when v_mine then
        (select count(*) from public.me_meeting_guests g
          where g.meeting_id = v_row.id and not public.account_field_visible_to(g.user_id, 'identity', v_me)) else
        (select count(*) from public.me_meeting_guests g
          where g.meeting_id = v_row.id and g.user_id <> v_me
            and not public.account_field_visible_to(g.user_id, 'identity', v_me)) end);
end;
$fn$;
revoke execute on function public.me_meeting_v1(uuid) from public, anon;
grant execute on function public.me_meeting_v1(uuid) to authenticated;

-- ── the calendar reads the meetings too
-- restates 1132: 16 of 101 lines change
create or replace function public.me_calendar_page(p_me uuid, p_from timestamptz, p_to timestamptz,
                                                   p_after_at timestamptz default null, p_after_key text default null,
                                                   p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
    select 'class', b.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b join mine on mine.id = b.member_id
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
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
$fn$;

revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)
  from public, anon, authenticated;

-- restates 1132
create or replace function public.me_calendar_feed_read_v1(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.me_calendar_feeds;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60);
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300);
  v_page jsonb;
  v_after_at timestamptz;
  v_after_key text;
  v_items jsonb := '[]'::jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item jsonb;
  v_n integer := 0;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, v_after_at, v_after_key, 500);
    v_items := v_items || coalesce(v_page -> 'items', '[]'::jsonb);
    v_n := v_n + 1;
    exit when v_page -> 'next' is null or jsonb_typeof(v_page -> 'next') = 'null' or v_n >= 4;
    v_after_at := (v_page -> 'next' ->> 'at')::timestamptz;
    v_after_key := v_page -> 'next' ->> 'key';
  end loop;
  for v_item in select value from jsonb_array_elements(v_items) loop
    -- a meeting called off leaves the other calendar
    -- and one the person has not accepted stays out of it: only what they arranged or said yes to
    continue when v_item ->> 'kind' = 'meeting' and v_item ->> 'state' not in ('organiser', 'accepted');
    if v_row.detail = 'busy' then
      -- busy: only what takes the person's time, with no word of what or where
      continue when v_item ->> 'until' is null;
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'title', v_row.busy_label);
    else
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'day', v_item -> 'day',
        'title', case when coalesce(v_item ->> 'title', '') = '' then v_item ->> 'kind' else v_item ->> 'title' end,
        'kind', v_item -> 'kind', 'business', v_item -> 'business', 'number', v_item -> 'number');
    end if;
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$fn$;

revoke execute on function public.me_calendar_feed_read_v1(text) from public, anon, authenticated;
grant execute on function public.me_calendar_feed_read_v1(text) to service_role;

-- ── the person's own export: their meetings
-- restates 0566: 10 of 94 lines change
CREATE OR REPLACE FUNCTION public.export_my_personal_data_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare v_me uuid := auth.uid();
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'format', 'deskilo.personal-export',
    'version', 1,
    'exported_at', now(),
    'home', public.personal_home_descriptor(),
    -- jsonb_build_object takes at most 100 arguments: a new key is appended
    -- with || inside an existing entry, never as another pair (#3123).
    'profile', (select (to_jsonb(p) - 'pin_hash') || jsonb_build_object('presence', (select to_jsonb(pr) from public.presence pr where pr.user_id = v_me))
      || jsonb_build_object('birthday', (select b.birthday from public.profile_birthdays b where b.user_id = v_me)) from public.profiles p where p.id = v_me),
    'personal_preferences', (select d.preferences from public.directory_people d
                               join public.profiles p on p.person_id = d.id where p.id = v_me),
    'account_about', (select to_jsonb(a) from public.account_about a where a.user_id = v_me),
    'account_contact_settings', (select to_jsonb(s) from public.account_contact_settings s where s.user_id = v_me),
    'account_field_audience', (select coalesce(jsonb_agg(to_jsonb(a)), '[]'::jsonb)
                                 from public.account_field_audience a where a.user_id = v_me),
    'account_field_audience_spaces', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                                        from public.account_field_audience_spaces s where s.user_id = v_me),
    'account_public_profiles', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                                  from public.account_public_profiles k where k.user_id = v_me),
    'public_person_cards', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                              from public.public_person_cards k where k.user_id = v_me),
    'account_blocks', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                         from public.account_blocks k where k.blocker = v_me),
    'account_conversations', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                from public.account_conversations c where v_me in (c.user_a, c.user_b)),
    'account_messages', (select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
                           from public.account_messages m
                           join public.account_conversations c on c.id = m.conversation_id
                          where v_me in (c.user_a, c.user_b)),
    'account_group_members', (select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
                                from public.account_group_members m where m.user_id = v_me),
    'account_group_messages', (select coalesce(jsonb_agg(to_jsonb(g)), '[]'::jsonb)
                                 from public.account_group_messages g where g.author_id = v_me),
    'message_reactions', (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
                            from public.message_reactions r where r.user_id = v_me),
    'message_stars', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                        from public.message_stars s where s.user_id = v_me),
    'workspace_favorites', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'workspace_network_id', f.workspace_network_id,
                                 'workspace_id', f.workspace_id,
                                 'created', f.created_datetime)), '[]'::jsonb)
                              from public.workspace_favorites f where f.user_id = v_me),
    'workspace_ratings', (select coalesce(jsonb_agg(jsonb_build_object(
                               'workspace_id', r.workspace_id, 'stars', r.stars,
                               'created', r.created_datetime)), '[]'::jsonb)
                            from public.workspace_ratings r where r.user_id = v_me),
    'public_directory_sources', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                                   from public.public_directory_sources s where s.registered_by = v_me),
    'privacy_notice_acknowledgments', (select coalesce(jsonb_agg(jsonb_build_object(
                                            'version', pn.version, 'acknowledged_at', pa.acknowledged_at,
                                            'legacy', pa.legacy) order by pa.acknowledged_at), '[]'::jsonb)
                                         from public.privacy_notice_acknowledgments pa
                                         join public.privacy_notices pn on pn.id = pa.notice_id
                                        where pa.user_id = v_me and pn.space_id is null),
    'workspace_refs', public.my_personal_workspace_refs_v1() -> 'refs',
    'coverage', jsonb_build_object(
      'covers', 'your personal account on this installation, without any workspace',
      'not_covered', jsonb_build_array(
        jsonb_build_object('store', 'workspaces', 'note', 'each workspace exports its own records on the installation that hosts it'),
        jsonb_build_object('store', 'other_installations', 'note', 'a separate installation is a separate controller'),
        jsonb_build_object('store', 'device_caches', 'note', 'held on your own devices'),
        jsonb_build_object('store', 'operator_backups', 'note', 'restored only by the operator; ask the controller'))))
    || jsonb_build_object('invoice_groups', (select coalesce(jsonb_agg(jsonb_build_object(
         'name', g.name,
         'created', g.created_datetime,
         'invoices', (select coalesce(jsonb_agg(jsonb_build_object(
                         'workspace_network_id', i.network_id,
                         'invoice_id', i.invoice_id,
                         'number', i.label,
                         'added', i.created_datetime) order by i.created_datetime), '[]'::jsonb)
                        from public.personal_invoice_group_items i
                       where i.group_id = g.id and i.user_id = v_me))
         order by g.name), '[]'::jsonb)
       from public.personal_invoice_groups g where g.user_id = v_me))
    -- #4735 M3: the meetings the person arranged, and the invitations they received with their answers
    || jsonb_build_object('meetings', (select coalesce(jsonb_agg(to_jsonb(m) order by m.starts_at), '[]'::jsonb)
                                         from public.me_meetings m where m.organiser = v_me),
                          'meeting_invitations', (select coalesce(jsonb_agg(jsonb_build_object(
                              'meeting_id', g.meeting_id, 'title', m.title, 'starts_at', m.starts_at,
                              'ends_at', m.ends_at, 'answer', g.answer, 'answered_at', g.answered_at)
                              order by m.starts_at), '[]'::jsonb)
                            from public.me_meeting_guests g join public.me_meetings m on m.id = g.meeting_id
                           where g.user_id = v_me));
end;
$fn$;
revoke execute on function public.export_my_personal_data_v1() from public, anon;
grant execute on function public.export_my_personal_data_v1() to authenticated;

select public.set_deskilo_schema_version(1133);
