-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new key in an answer; a request and a decision come without a title, and an app of the last release then calls them by their
--  kind, in the person's language)
--
-- A person's calendar speaks in words, and so does the calendar file their phone reads.
--
--   * A request and a decision had a title made of two codes ("reservation.created"). Their title is empty now, and beside it
--     'about' says what they are about: {"type", "action"}. The words are the reader's. The service that will offer the space of a
--     person to other programs takes 'about' over as it is.
--   * The calendar file holds no requests and no decisions: they are nothing another calendar has to keep free.
--   * A date without a title goes out under the name of its business, never under the code of its kind.

-- (with the line on work that waits, which 1407 patched into it)
-- restates 1392: 6 of 152 lines change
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
        and g.member_id=public.class_guest_of(g.workspace_id,p_me)
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where (mine.id is not null or g.account_id is not null) and b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, '', e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, '', e.status, null, null, null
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
  -- the project books the person may read, with their business's clock, and whether a partner's work is theirs to read
  books as (
    select mine.workspace_id, w.timezone, public.member_has_permission(mine.id, 'managePurchases') as purchases
      from mine join public.workspaces w on w.id = mine.workspace_id
     where public.project_book_readable_by(mine.id)
  ),
  -- what a project puts on a calendar: its work, at its hour or for the whole day, its first day and its last. The id is the
  -- project's, which a tap opens; the key names the entry or the day, so it stays when the date moves.
  project_dates as (
    select e.project, b.workspace_id, b.timezone, e.at_time, e.minutes, e.day, e.label as title, 'entry'::text as state,
           'project:' || e.id::text as key
      from public.project_entries e join books b on b.workspace_id = e.workspace_id
     where e.kind <> 'Partner' and e.review is null and (e.supplier is null or b.purchases)
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.starts, p.title, 'first', 'project:' || p.id::text || ':first'
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.ends, p.title, 'last', 'project:' || p.id::text || ':last'
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
     where p.ends is not null
  ),
  dated as (
    select it.*, null::text as role, false as all_day, null::date as own_day, it.kind || ':' || it.id::text as key from items it
    union all
    -- the classes the person leads, each once; teaching one comes before organising it
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null,
           led.role, false, null, 'teaching:' || s.id::text
      from (select l.session_id, max(l.role) as role from mine
              join public.session_practitioners p on p.member_id = mine.id
              join public.session_leaders l on l.practitioner_id = p.id
             group by l.session_id) led
      join public.sessions s on s.id = led.session_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'project', d.project, d.workspace_id, true, d.at_time, d.at_time + make_interval(mins => d.minutes), d.title, d.state,
           null, null, null, null, false, null, d.key
      from project_dates d
     where d.at_time is not null and d.at_time < p_to and d.at_time + make_interval(mins => d.minutes) > p_from
    union all
    -- An all-day date is a day, not an hour. The period is the reader's, whose clock is not known here: every day that can
    -- touch it between the clocks of UTC-12 and UTC+14 is answered with its day, and the reader keeps the days of theirs.
    select 'project', d.project, d.workspace_id, true, d.day::timestamp at time zone d.timezone, null, d.title, d.state,
           null, null, null, null, true, d.day, d.key
      from project_dates d
     where d.at_time is null
       and (d.day::timestamp at time zone 'UTC') - make_interval(hours => 14) < p_to
       and (d.day::timestamp at time zone 'UTC') + make_interval(hours => 36) > p_from
  ),
  page as (
    select it.* from dated it
     where p_after_at is null or (it.at, it.key) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.key
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', coalesce(w.name, ''), 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'role', p.role, 'all_day', p.all_day,
           -- what a request or a decision is about, as codes: the reader has the words for them in their language
           'about', case when e.id is not null then jsonb_build_object('type', e.type, 'action', e.action) end,
           'day', coalesce(p.own_day, (p.at at time zone coalesce(w.timezone, 'UTC'))::date)) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p left join public.workspaces w on w.id = p.workspace_id
    left join public.events e on p.kind in ('request', 'decision') and e.id = p.id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$function$;

-- restates 1375: 4 of 50 lines change
CREATE OR REPLACE FUNCTION public.me_calendar_feed_read_v1(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.me_calendar_feeds;
  v_from timestamptz := date_trunc('day', now()) - make_interval(days => 60);
  v_to timestamptz := date_trunc('day', now()) + make_interval(days => 300);
  v_page jsonb;
  v_next jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  select * into v_row from public.me_calendar_feeds f
   where f.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  if not found then
    return null;
  end if;
  -- 20 pages of 500: 10,000 dates in 360 days, 27 a day. The nearest dates come first, so what is beyond is the farthest away.
  for v_n in 1..20 loop
    v_page := public.me_calendar_page(v_row.user_id, v_from, v_to, (v_next ->> 'at')::timestamptz, v_next ->> 'key', 500);
    v_out := v_out || coalesce((
      select jsonb_agg(case when v_row.detail = 'busy' then
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'title', v_row.busy_label)
        else
          jsonb_build_object('uid', x.uid, 'start', x.i -> 'at', 'end', x.i -> 'until', 'day', x.i -> 'day', 'all_day', x.i -> 'all_day',
            -- a date without a title goes under the name of its business, and one of no business under the person's own word
            'title', coalesce(nullif(x.i ->> 'title', ''), nullif(x.i ->> 'business', ''), v_row.busy_label),
            'kind', x.i -> 'kind', 'business', x.i -> 'business', 'number', x.i -> 'number')
        end order by x.n)
        from (select e.i, e.n, encode(extensions.digest('deskilo-me|' || (e.i ->> 'key'), 'sha256'), 'hex') || '@deskilo.app' as uid
                from jsonb_array_elements(v_page -> 'items') with ordinality e(i, n)) x
       where case
         -- what somebody asked for or decided is no date another calendar has to keep free
         when x.i ->> 'kind' in ('request', 'decision') then false
         -- busy: only what takes the person's time, with no word of what or where; a day without an hour takes none
         when v_row.detail = 'busy' then x.i ->> 'until' is not null and public.me_takes_time(v_row.user_id, x.i)
         -- a date that is not sure stays out: an unanswered or called-off meeting, a place on a waiting list, an appointment that ran out
         when x.i ->> 'kind' in ('meeting', 'class', 'teaching') then public.me_takes_time(v_row.user_id, x.i)
         else true end), '[]'::jsonb);
    v_next := v_page -> 'next';
    exit when coalesce(jsonb_typeof(v_next), 'null') = 'null';
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$function$;

revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer) from public, anon, authenticated;
revoke execute on function public.me_calendar_feed_read_v1(text) from public, anon, authenticated;
grant execute on function public.me_calendar_feed_read_v1(text) to service_role;

select public.set_deskilo_schema_version(1436);
