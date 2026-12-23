-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; the calendars answer more dates and the new keys role, all_day and roster beside the old ones: an app of
-- the last release shows a project's date by its title, at the first hour of the day, and leaves the new keys unread)
--
-- The calendars follow who leads a class and the projects a person may read.
--
--   * calendar_items: the classes a person leads, without a right to the services, once each, with their role.
--   * me_calendar_page: the classes led in every business, with the role; the dated work and the first and last day of the
--     projects of each business whose project book the person may read. The title alone: no amount, number or customer.
--   * me_calendar_feed_read_v1: says which dates are days without an hour. The busy feed leaves those out.

-- Whether [p_member_id] may read the project book of their business: active, with the right to issue invoices, the book on.
-- project_work_v1 asks the same of its caller; a calendar asks it for a person who is not signed in there.
create function public.project_book_readable_by(p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.members m
                  where m.id = p_member_id and m.status = 'active'
                    and public.feature_effective(m.workspace_id, 'standaloneInvoicing')
                    and public.member_has_permission(m.id, 'issueInvoices'))
$function$;
revoke execute on function public.project_book_readable_by(uuid) from public, anon, authenticated;

-- restates 1085: 14 of 346 lines change
CREATE OR REPLACE FUNCTION public.calendar_items(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_kinds text[] DEFAULT NULL::text[], p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_subject uuid;
  v_self boolean;
  v_admin boolean;
  v_money boolean;
  v_want text[];
  v_items jsonb := '[]'::jsonb;
  v_locked text[] := '{}';
  v_rows jsonb;
begin
  v_me := public.my_active_member(p_workspace_id);
  v_subject := coalesce(p_member_id, v_me.id);
  v_self := v_subject = v_me.id;
  v_admin := public.has_permission(p_workspace_id, 'manageReservations');
  v_money := v_self or public.may_view_member_finances(v_subject);
  v_want := coalesce(p_kinds, array['reservation','checkin','checkout','event',
                                     'message','invoice','payment','consumption','reminder',
                                     'due','scheduled','validation','lease','session']);
  if p_to <= p_from or p_to - p_from > make_interval(days => (public.setting_value(null, 'calendar.range_days') #>> '{}')::int) then
    perform public.refuse('DKO12',
      jsonb_build_object('reason', 'calendar_range', 'max_days', (public.setting_value(null, 'calendar.range_days') #>> '{}')::int),
      format('calendar range must be positive and at most %s days', (public.setting_value(null, 'calendar.range_days') #>> '{}')::int));
  end if;
  if not exists (select 1 from public.members where id = v_subject
                   and workspace_id = p_workspace_id) then
    perform public.refuse('DKO13', '{"reason": "member_unknown"}'::jsonb, 'no such member');
  end if;

  -- reservations, check-ins, check-outs ────────────────────────────
  if v_want && array['reservation','checkin','checkout'] then
    select coalesce(jsonb_agg(x order by x->>'at'), '[]'::jsonb) into v_rows from (
      select jsonb_build_object(
        'kind', 'reservation', 'id', r.id, 'at', r.starts_at, 'until', r.ends_at,
        'member_id', r.member_id, 'title', coalesce(r.space_label, ''),
        'status', r.status, 'link', jsonb_build_object('type','reservation','id', r.id)) x
        from public.reservations r
       where r.workspace_id = p_workspace_id and r.member_id = v_subject
         and (not public.workspace_has_external_level(r.workspace_id)
              or public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id,
                                                  r.desk_id, r.office_id, r.level_id, r.removed_place_hidden))
         and r.status <> 'cancelled'
         and r.starts_at < p_to and r.ends_at > p_from
         and 'reservation' = any(v_want)
      union all
      select jsonb_build_object(
        'kind', 'checkin', 'id', r.id || ':in', 'at', r.checked_in_at,
        'member_id', r.member_id, 'title', coalesce(r.space_label, ''),
        'link', jsonb_build_object('type','reservation','id', r.id))
        from public.reservations r
       where r.workspace_id = p_workspace_id and r.member_id = v_subject
         and (not public.workspace_has_external_level(r.workspace_id)
              or public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id,
                                                  r.desk_id, r.office_id, r.level_id, r.removed_place_hidden))
         and r.checked_in_at >= p_from and r.checked_in_at < p_to
         and 'checkin' = any(v_want)
      union all
      select jsonb_build_object(
        'kind', 'checkout', 'id', r.id || ':out', 'at', r.checked_out_at,
        'member_id', r.member_id, 'title', coalesce(r.space_label, ''),
        'link', jsonb_build_object('type','reservation','id', r.id))
        from public.reservations r
       where r.workspace_id = p_workspace_id and r.member_id = v_subject
         and (not public.workspace_has_external_level(r.workspace_id)
              or public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id,
                                                  r.desk_id, r.office_id, r.level_id, r.removed_place_hidden))
         and r.checked_out_at >= p_from and r.checked_out_at < p_to
         and 'checkout' = any(v_want)
    ) s;
    v_items := v_items || v_rows;
  end if;

  -- reminders: upcoming own reservations, as the device schedules them
  if 'reminder' = any(v_want) then
    if v_self then
      select coalesce(jsonb_agg(jsonb_build_object(
        'kind', 'reminder', 'id', r.id || ':rem', 'at', r.starts_at - make_interval(mins => (public.setting_value(p_workspace_id, 'booking.check_in_reminder_lead_minutes') #>> '{}')::int),
        'member_id', r.member_id, 'title', coalesce(r.space_label, ''),
        'link', jsonb_build_object('type','reservation','id', r.id))
        order by r.starts_at), '[]'::jsonb) into v_rows
        from public.reservations r
       where r.workspace_id = p_workspace_id and r.member_id = v_subject
         and (not public.workspace_has_external_level(r.workspace_id)
              or public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id,
                                                  r.desk_id, r.office_id, r.level_id, r.removed_place_hidden))
         and r.status = 'reserved' and r.starts_at > now()
         and r.starts_at - make_interval(mins => (public.setting_value(p_workspace_id, 'booking.check_in_reminder_lead_minutes') #>> '{}')::int) >= p_from
         and r.starts_at - make_interval(mins => (public.setting_value(p_workspace_id, 'booking.check_in_reminder_lead_minutes') #>> '{}')::int) < p_to;
      v_items := v_items || v_rows;
    else
      v_locked := array_append(v_locked, 'reminder');
    end if;
  end if;

  -- events: the feed's rule
  if 'event' = any(v_want) then
    select coalesce(jsonb_agg(jsonb_build_object(
      'kind', 'event', 'id', e.id, 'at', e.created_at,
      'member_id', coalesce(e.subject_member_id, e.actor_member_id),
      'title', e.type || '.' || e.action, 'status', e.status,
      'payload', e.payload,
      'link', jsonb_build_object('type','event','id', e.id)) order by e.created_at), '[]'::jsonb)
      into v_rows
      from public.events e
     where e.workspace_id = p_workspace_id
       and e.created_at >= p_from and e.created_at < p_to
       and (e.actor_member_id = v_subject or e.subject_member_id = v_subject)
       and (v_admin or e.actor_member_id = v_me.id or e.subject_member_id = v_me.id)
       and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
       and public.booking_event_visible(e.workspace_id, e.reservation_id);
    v_items := v_items || v_rows;
  end if;

  -- messages: participants only, whatever the role
  -- #843 validations: the decision, at the moment it was taken.
  -- Same reach as the event it decided; a decision nobody may see is
  -- not listed, and 'locked' says so.
  if 'validation' = any(v_want) then
    select coalesce(jsonb_agg(jsonb_build_object(
      'kind', 'validation', 'id', d.id, 'at', d.decided_at,
      'member_id', d.member_id,
      'title', e.type || '.' || case when d.decision = 'accept'
                 then 'validated' else 'refused' end,
      'status', d.decision,
      'payload', jsonb_build_object(
        'event_id', e.id, 'event_type', e.type, 'event_action', e.action,
        'by_system', d.decided_by_system,
        'subject_member_id', e.subject_member_id),
      'link', jsonb_build_object('type','event','id', e.id))
      order by d.decided_at), '[]'::jsonb)
      into v_rows
      from public.event_decisions d
      join public.events e on e.id = d.event_id
     where e.workspace_id = p_workspace_id
       and d.decided_at >= p_from and d.decided_at < p_to
       and (e.actor_member_id = v_subject or e.subject_member_id = v_subject
            or d.member_id = v_subject)
       and (v_admin or e.actor_member_id = v_me.id
            or e.subject_member_id = v_me.id or d.member_id = v_me.id)
       and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
       and public.booking_event_visible(e.workspace_id, e.reservation_id);
    v_items := v_items || v_rows;
  end if;

  if 'message' = any(v_want) then
    if v_self then
      select coalesce(jsonb_agg(jsonb_build_object(
        'kind', 'message', 'id', n.id, 'at', n.created_at,
        'member_id', n.from_member_id,
        'title', coalesce(c.title, ''), 'body', left(n.body, 120),
        'link', jsonb_build_object('type','conversation','id', n.conversation_id))
        order by n.created_at), '[]'::jsonb) into v_rows
        from public.member_notes n
        left join public.conversations c on c.id = n.conversation_id
       where n.workspace_id = p_workspace_id
         and n.created_at >= p_from and n.created_at < p_to
         and n.conversation_id is not null
         and public.can_read_member_note(n.workspace_id, n.from_member_id, n.to_member_id, n.conversation_id, n.created_at);
      v_items := v_items || v_rows;
    else
      -- Another member's messages: only those in conversations I am
      -- ALSO in — which is exactly what I could read in the thread.
      select coalesce(jsonb_agg(jsonb_build_object(
        'kind', 'message', 'id', n.id, 'at', n.created_at,
        'member_id', n.from_member_id,
        'title', coalesce(c.title, ''), 'body', left(n.body, 120),
        'link', jsonb_build_object('type','conversation','id', n.conversation_id))
        order by n.created_at), '[]'::jsonb) into v_rows
        from public.member_notes n
        left join public.conversations c on c.id = n.conversation_id
       where n.workspace_id = p_workspace_id
         and n.created_at >= p_from and n.created_at < p_to
         and n.from_member_id = v_subject
         and n.conversation_id is not null
         and public.can_read_member_note(n.workspace_id, n.from_member_id, n.to_member_id, n.conversation_id, n.created_at);
      v_items := v_items || v_rows;
      if jsonb_array_length(v_rows) = 0 then v_locked := array_append(v_locked, 'message'); end if;
    end if;
  end if;

  -- money: self or the finance permission; logged when it is not self
  if v_want && array['invoice','payment','consumption','due','scheduled'] then
    if v_money then
      if not v_self then
        insert into public.data_access_log
          (workspace_id, actor_member_id, subject_member_id, category)
        values (p_workspace_id, v_me.id, v_subject, 'finances');
      end if;
      select coalesce(jsonb_agg(x order by x->>'at'), '[]'::jsonb) into v_rows from (
        select jsonb_build_object(
          'kind', 'invoice', 'id', i.id, 'at', i.issued_at, 'member_id', i.member_id,
          'title', i.number, 'amount_cents', i.total_cents, 'currency', i.currency,
          'status', case when i.voided_at is not null then 'voided' else 'issued' end,
          'link', jsonb_build_object('type','invoice','id', i.id)) x
          from public.invoices i
         where i.workspace_id = p_workspace_id and i.member_id = v_subject
           and i.issued_at >= p_from and i.issued_at < p_to
           and 'invoice' = any(v_want)
        union all
        select jsonb_build_object(
          'kind', case when le.category = 'payment' then 'payment' else 'consumption' end,
          'id', le.id, 'at', coalesce(le.occurred_on::timestamptz, le.created_at),
          'member_id', le.member_id, 'title', le.description,
          'amount_cents', case when le.kind = 'credit' then le.amount_cents else -le.amount_cents end,
          'category', le.category, 'period', le.period,
          'link', jsonb_build_object('type','ledger','period', le.period))
          from public.ledger_entries le
         where le.workspace_id = p_workspace_id and le.member_id = v_subject
           and coalesce(le.occurred_on::timestamptz, le.created_at) >= p_from
           and coalesce(le.occurred_on::timestamptz, le.created_at) < p_to
           and ((le.category = 'payment' and 'payment' = any(v_want))
             or (le.category <> 'payment' and 'consumption' = any(v_want)))
        union all
        -- #818 — the payment term of an OPEN invoice (no match row, not
        -- voided, not regrouped): the day the money is expected.
        select jsonb_build_object(
          'kind', 'due', 'id', i.id || ':due',
          'at', i.issued_at + make_interval(days => least(greatest((public.setting_value(w.id, 'dunning.first_after_days') #>> '{}')::int, 1), 365)),
          'member_id', i.member_id, 'title', i.number,
          'amount_cents', i.total_cents, 'currency', i.currency,
          'status', 'open',
          'link', jsonb_build_object('type','invoice','id', i.id))
          from public.invoices i
          join public.workspaces w on w.id = i.workspace_id
         where i.workspace_id = p_workspace_id and i.member_id = v_subject
           and i.voided_at is null and i.total_cents > 0
           and i.settled_by_invoice_id is null
           and not exists (select 1 from public.invoice_matches m where m.invoice_id = i.id)
           and i.issued_at + make_interval(days => least(greatest((public.setting_value(w.id, 'dunning.first_after_days') #>> '{}')::int, 1), 365)) >= p_from
           and i.issued_at + make_interval(days => least(greatest((public.setting_value(w.id, 'dunning.first_after_days') #>> '{}')::int, 1), 365)) < p_to
           and 'due' = any(v_want)
        union all
        -- #818 — a scheduled expense's occurrence still to be settled.
        select jsonb_build_object(
          'kind', 'scheduled', 'id', o.id,
          'at', (o.due_on::timestamp at time zone w.timezone),
          'member_id', o.member_id, 'title', s.title,
          'amount_cents', -o.amount_cents, 'currency', w.currency_code,
          'status', case o.status when 'awaiting_member' then 'pending'
                                  when 'pending_validation' then 'pending'
                                  else o.status end,
          'link', jsonb_build_object('type','ledger','period', to_char(o.due_on, 'YYYY-MM')))
          from public.expense_occurrences o
          join public.expense_schedules s on s.id = o.schedule_id
          join public.workspaces w on w.id = o.workspace_id
         where o.workspace_id = p_workspace_id and o.member_id = v_subject
           and o.status in ('awaiting_member','pending_validation')
           and (o.due_on::timestamp at time zone w.timezone) >= p_from
           and (o.due_on::timestamp at time zone w.timezone) < p_to
           and 'scheduled' = any(v_want)
      ) s;
      v_items := v_items || v_rows;
    else
      v_locked := v_locked || array['invoice','payment','consumption','due','scheduled'];
    end if;
  end if;

  -- #2569 -- the lease reminders of the person responsible for a premises lease.
  if v_self and 'lease' = any(v_want) and public.feature_effective(p_workspace_id, 'premisesLease') then
    select coalesce(jsonb_agg(x order by x->>'at'), '[]'::jsonb) into v_rows from (
      select jsonb_build_object(
        'kind', 'lease', 'id', l.id || ':notice',
        'at', ((l.fixed_until - make_interval(months => l.notice_months))::date::timestamp at time zone w.timezone),
        'member_id', l.responsible_member_id, 'title', l.premises, 'status', 'notice_deadline',
        'link', jsonb_build_object('type', 'ledger',
          'period', to_char((l.fixed_until - make_interval(months => l.notice_months))::date, 'YYYY-MM'))) x
        from public.premises_leases l
        join public.workspaces w on w.id = l.workspace_id
       where l.workspace_id = p_workspace_id and l.responsible_member_id = v_subject
         and l.status in ('draft', 'active') and l.fixed_until is not null
         and ((l.fixed_until - make_interval(months => l.notice_months))::date::timestamp at time zone w.timezone) >= p_from
         and ((l.fixed_until - make_interval(months => l.notice_months))::date::timestamp at time zone w.timezone) < p_to
      union all
      select jsonb_build_object(
        'kind', 'lease', 'id', l.id || ':end',
        'at', (coalesce(l.effective_end, l.fixed_until)::timestamp at time zone w.timezone),
        'member_id', l.responsible_member_id, 'title', l.premises, 'status', 'end',
        'link', jsonb_build_object('type', 'ledger', 'period', to_char(coalesce(l.effective_end, l.fixed_until), 'YYYY-MM')))
        from public.premises_leases l
        join public.workspaces w on w.id = l.workspace_id
       where l.workspace_id = p_workspace_id and l.responsible_member_id = v_subject
         and coalesce(l.effective_end, l.fixed_until) is not null
         and (coalesce(l.effective_end, l.fixed_until)::timestamp at time zone w.timezone) >= p_from
         and (coalesce(l.effective_end, l.fixed_until)::timestamp at time zone w.timezone) < p_to
    ) s;
    v_items := v_items || v_rows;
  end if;

  -- #3636 -- the classes, while the sessions are on: the ones the person booked, waits for or holds (seen by them, or by
  -- who manages the bookings), the scheduled ones they lead, and every scheduled one of the business for who may manage the
  -- services. Each shows once; role says how the person leads it, and roster that its link opens the roster.
  if 'session' = any(v_want) and public.feature_effective(p_workspace_id, 'sessions') then
    select coalesce(jsonb_agg(x order by x->>'at'), '[]'::jsonb) into v_rows from (
      select jsonb_build_object(
        'kind', 'session', 'id', b.id, 'at', s.starts_at, 'until', s.ends_at,
        'member_id', b.member_id, 'title', coalesce(sv.name, ''), 'body', coalesce(r.name, ''),
        'status', b.state, 'role', led.role,
        'link', jsonb_build_object('type', 'session', 'id', s.id)) x
        from public.session_bookings b
        join public.sessions s on s.id = b.session_id
        left join lateral (select max(l.role) as role from public.session_leaders l
                             join public.session_practitioners p on p.id = l.practitioner_id
                            where l.session_id = s.id and p.member_id = v_subject) led on true
        left join public.services sv on sv.id = s.service_id
        left join public.session_rooms r on r.id = s.room_id
       where b.workspace_id = p_workspace_id and b.member_id = v_subject
         and (v_self or v_admin)
         and b.state <> 'cancelled'
         and s.starts_at < p_to and s.ends_at > p_from
      union all
      select jsonb_build_object(
        'kind', 'session', 'id', s.id, 'at', s.starts_at, 'until', s.ends_at,
        'member_id', v_subject, 'title', coalesce(sv.name, ''), 'body', coalesce(r.name, ''),
        'status', s.state, 'role', led.role,
        'link', case when may.manage then jsonb_build_object('type', 'timetable', 'id', s.id)
                     else jsonb_build_object('type', 'session', 'id', s.id, 'roster', true) end)
        from public.sessions s
        cross join (select public.has_permission(p_workspace_id, 'manageServices') as manage) may
        left join lateral (select max(l.role) as role from public.session_leaders l
                             join public.session_practitioners p on p.id = l.practitioner_id
                            where l.session_id = s.id and p.member_id = v_subject) led on true
        left join public.services sv on sv.id = s.service_id
        left join public.session_rooms r on r.id = s.room_id
       where s.workspace_id = p_workspace_id and v_self
         and (may.manage or led.role is not null)
         and s.state = 'scheduled'
         and s.starts_at < p_to and s.ends_at > p_from
         and not exists (select 1 from public.session_bookings b
                          where b.session_id = s.id and b.member_id = v_subject and b.state <> 'cancelled')
    ) q;
    v_items := v_items || v_rows;
  end if;

  return jsonb_build_object(
    'subject_member_id', v_subject,
    'locked', to_jsonb(v_locked),
    'items', v_items
  );
end;
$function$;

-- restates 1265: 54 of 149 lines change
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
     where e.supplier is null or b.purchases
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
           'day', coalesce(p.own_day, (p.at at time zone coalesce(w.timezone, 'UTC'))::date)) order by p.at, p.key), '[]'::jsonb),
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

-- restates 1134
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
      -- busy: only what takes the person's time, with no word of what or where; a day without an hour takes none
      continue when v_item ->> 'until' is null;
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'title', v_row.busy_label);
    else
      v_out := v_out || jsonb_build_object(
        'uid', encode(extensions.digest('deskilo-me|' || (v_item ->> 'key'), 'sha256'), 'hex') || '@deskilo.app',
        'start', v_item -> 'at', 'end', v_item -> 'until', 'day', v_item -> 'day', 'all_day', v_item -> 'all_day',
        'title', case when coalesce(v_item ->> 'title', '') = '' then v_item ->> 'kind' else v_item ->> 'title' end,
        'kind', v_item -> 'kind', 'business', v_item -> 'business', 'number', v_item -> 'number');
    end if;
  end loop;
  return jsonb_build_object('detail', v_row.detail, 'items', v_out);
end;
$function$;

-- who may call them stays as it is: the calendar of a business its members, the other two the server alone
revoke execute on function public.calendar_items(uuid, timestamptz, timestamptz, text[], uuid) from public, anon;
revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer) from public, anon, authenticated;
revoke execute on function public.me_calendar_feed_read_v1(text) from public, anon, authenticated;

select public.set_deskilo_schema_version(1333);
