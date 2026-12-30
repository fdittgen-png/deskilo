-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two inner functions; two functions restated, with new keys in the answer of the calendar. An app of the last release shows the
--  new dates like the others; for a due day with nothing to pay it leaves the amount out)
--
-- The person's own calendar, and the calendar address, show the work that was given to them and the invoices they look after.
--
--   * project_own_work_closed and project_own_work say, once, whether a person reads their own work on the projects of a
--     business and which entries it is: the page Time asks them, and so does the calendar.
--   * An invoice somebody was given to look after is on their calendar in every business, also where they are a member.
--   * A due day carries what is still to pay; the date of an invoice says whose invoice it is.

-- Why this member does not read their own work on the projects of the business: 'right' (no active member who may record
-- time), 'feature' (the business does not use it), or null when they read it.
create function public.project_own_work_closed(p_member_id uuid)
returns text language sql stable security definer set search_path to '' as $function$
  select case when not exists (select 1 from public.members m where m.id = p_member_id and m.status = 'active' and not m.is_kiosk
                                  and public.member_has_permission(m.id, 'recordProjectTime')) then 'right'
              when not exists (select 1 from public.members m where m.id = p_member_id
                                  and public.feature_effective(m.workspace_id, 'standaloneInvoicing')
                                  and public.feature_effective(m.workspace_id, 'projectTime')) then 'feature' end
$function$;
revoke execute on function public.project_own_work_closed(uuid) from public, anon, authenticated;

-- The entries of the project book that are this member's own: the time they recorded, and the events they were given in a
-- project whose team they are on. None when they do not read their own work.
create function public.project_own_work(p_member_id uuid)
returns setof public.project_entries language sql stable security definer set search_path to '' as $function$
  select x.* from public.members m join public.project_entries x on x.workspace_id = m.workspace_id and x.worker = m.id
   where m.id = p_member_id and public.project_own_work_closed(p_member_id) is null
     and (x.kind = 'Time' or (x.kind = 'Event' and exists (select 1 from public.project_entries t
            where t.workspace_id = x.workspace_id and t.project = x.project and t.kind = 'Partner' and t.worker = m.id)))
$function$;
revoke execute on function public.project_own_work(uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once: %', left(p_old, 80) using errcode = 'DKN02';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- The page Time asks the two functions above; what it answers and refuses stays the same.
do $patch$
declare
  v_def text := pg_get_functiondef('public.project_member_time(uuid, text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  booked jsonb;
$a$, $n$  booked jsonb;
  closed text;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$  if me.id is null or me.is_kiosk or not public.has_permission(w,'recordProjectTime') or (op<>'mine' and public.mcp_is_delegated()) then$a$, $n$  closed:=public.project_own_work_closed(me.id);
  if closed='right' or (op<>'mine' and public.mcp_is_delegated()) then$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$  if not public.feature_effective(w,'standaloneInvoicing') or not public.feature_effective(w,'projectTime') then$a$, $n$  if closed is not null then$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$          from public.project_entries x where x.workspace_id=w and x.kind='Time' and x.worker=me.id),$a$, $n$          from public.project_own_work(me.id) x where x.kind='Time'),$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$          from public.project_entries x where x.workspace_id=w and x.kind='Event' and x.worker=me.id and x.project in (select t.id from team t))));$a$, $n$          from public.project_own_work(me.id) x where x.kind='Event')));$n$);
  execute v_def;
end
$patch$;

-- The dates of one person, page after page. New: the work given to them where they do not read the project book, invoices they look
-- after in a business they belong to, what is still to pay on a due day, and whose invoice it is.
-- restates 1434: 38 of 177 lines change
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
    -- whose invoices the person looks after, also in a business they belong to; their own record there is not received
    select distinct g.workspace_id, g.financial_subject_id, mine.id is not null as member
      from public.billing_access_grants g left join mine on mine.workspace_id = g.workspace_id
     where g.principal_user_id = p_me and g.accepted_at is not null and g.revoked_at is null
       and (mine.id is null or g.financial_subject_id <> all (public.member_records(mine.id)))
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
    select 'invoice', i.id, i.workspace_id, g.member, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, g.member, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', null, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, g.member, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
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
           'project:' || e.id::text as key, null::text as place, false as own
      from public.project_entries e join books b on b.workspace_id = e.workspace_id
     where e.kind <> 'Partner' and e.review is null and (e.supplier is null or b.purchases)
    union all
    -- who does not read the book reads there what they were given to do and the time they recorded, not a time refused
    select e.project, mine.workspace_id, w.timezone, e.at_time, e.minutes, e.day, e.label, 'entry', 'project:' || e.id::text, e.place, true
      from mine join public.workspaces w on w.id = mine.workspace_id
     cross join lateral public.project_own_work(mine.id) e
     where e.review is distinct from 'returned' and not exists (select 1 from books b where b.workspace_id = mine.workspace_id)
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.starts, p.title, 'first', 'project:' || p.id::text || ':first', null, false
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
    union all
    select p.id, b.workspace_id, b.timezone, null, null, p.ends, p.title, 'last', 'project:' || p.id::text || ':last', null, false
      from public.freelance_projects p join books b on b.workspace_id = p.workspace_id
     where p.ends is not null
  ),
  dated as (
    select it.*, null::text as role, false as all_day, null::date as own_day, it.kind || ':' || it.id::text as key,
           null::text as place, false as own from items it
    union all
    -- the classes the person leads, each once; teaching one comes before organising it
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null,
           led.role, false, null, 'teaching:' || s.id::text, null, false
      from (select l.session_id, max(l.role) as role from mine
              join public.session_practitioners p on p.member_id = mine.id
              join public.session_leaders l on l.practitioner_id = p.id
             group by l.session_id) led
      join public.sessions s on s.id = led.session_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'project', d.project, d.workspace_id, true, d.at_time, d.at_time + make_interval(mins => d.minutes), d.title, d.state,
           null, null, null, null, false, null, d.key, d.place, d.own
      from project_dates d
     where d.at_time is not null and d.at_time < p_to and d.at_time + make_interval(mins => d.minutes) > p_from
    union all
    -- An all-day date is a day, not an hour. The period is the reader's, whose clock is not known here: every day that can
    -- touch it between the clocks of UTC-12 and UTC+14 is answered with its day, and the reader keeps the days of theirs.
    select 'project', d.project, d.workspace_id, true, d.day::timestamp at time zone d.timezone, null, d.title, d.state,
           null, null, null, null, true, d.day, d.key, d.place, d.own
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
  ),
  -- what is still to pay on the due days of this page, asked once for all of them
  owed as (
    select b.invoice_id, b.to_collect, b.waiting
      from public.invoice_balances(array(select it.id from page it where it.kind = 'invoice_due')) b
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', coalesce(w.name, ''), 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title,
           -- a due day: something is to pay, a payment for the rest waits for its approval, or nothing is to pay any more
           'state', case when p.kind <> 'invoice_due' then p.state when o.to_collect > 0 then 'due'
                         when o.waiting > 0 then 'waiting' else 'paid' end,
           'amount_minor', case when p.kind = 'invoice_due' then nullif(o.to_collect, 0) else p.amount_minor end,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'role', p.role, 'all_day', p.all_day, 'place', p.place, 'own', p.own,
           -- the invoice a date is about, and whose it is as the business names them
           'invoice_id', iv.id,
           'billed_as', nullif(btrim(concat_ws(' ', nullif(bp.company, ''), nullif(btrim(concat_ws(' ', bp.first_name, bp.last_name)), ''))), ''),
           -- what a request or a decision is about, as codes: the reader has the words for them in their language
           'about', case when e.id is not null then jsonb_build_object('type', e.type, 'action', e.action) end,
           'day', coalesce(p.own_day, (p.at at time zone coalesce(w.timezone, 'UTC'))::date)) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p left join public.workspaces w on w.id = p.workspace_id
    left join public.events e on p.kind in ('request', 'decision') and e.id = p.id
    left join owed o on p.kind = 'invoice_due' and o.invoice_id = p.id
    left join public.invoice_reminders rs on p.kind = 'reminder' and rs.id = p.id
    left join public.invoices iv on iv.id = case when p.kind in ('invoice', 'invoice_due') then p.id else rs.invoice_id end
    left join public.billing_parties bp on bp.member_id = iv.member_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$function$;
revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer) from public, anon, authenticated;

-- The calendar address says where a date takes place, to who chose the full dates.
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.me_calendar_feed_read_v1(text)'::regprocedure),
    $a$            'kind', x.i -> 'kind', 'business', x.i -> 'business', 'number', x.i -> 'number')$a$,
    $n$            'kind', x.i -> 'kind', 'business', x.i -> 'business', 'number', x.i -> 'number', 'place', x.i -> 'place')$n$);
end
$patch$;

select public.set_deskilo_schema_version(1527);
