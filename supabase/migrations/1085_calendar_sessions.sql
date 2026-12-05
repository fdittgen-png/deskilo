-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (calendar_items gains the kind 'session'; an app of the last release reads such a row as an event titled with the
-- class, and its link opens nothing)
--
-- #3636 (the calendar kind of studio S7): a person's classes are in their calendar. calendar_items() answers the kind
-- 'session' while the sessions are on:
--   * a member sees the classes they booked, wait for, were offered or hold (never a cancelled booking), and who manages
--     the bookings sees them in that member's calendar too;
--   * who may manage the services also sees every scheduled session of the business, once (a class they booked
--     themselves is their booking row);
--   * each row is the class (its service's name), its room, its start and end, and links to the classes.
-- Restated whole from the live definition (0133, patched since), with 'session' among the kinds asked by default; its
-- two refusals now carry their codes (DKO12 the range, DKO13 an unknown member) and keep their sentences.

-- restates 0133: 41 of 337 lines change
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
  -- who manages the bookings), and every scheduled one of the business for who may manage the services.
  if 'session' = any(v_want) and public.feature_effective(p_workspace_id, 'sessions') then
    select coalesce(jsonb_agg(x order by x->>'at'), '[]'::jsonb) into v_rows from (
      select jsonb_build_object(
        'kind', 'session', 'id', b.id, 'at', s.starts_at, 'until', s.ends_at,
        'member_id', b.member_id, 'title', coalesce(sv.name, ''), 'body', coalesce(r.name, ''),
        'status', b.state,
        'link', jsonb_build_object('type', 'session', 'id', s.id)) x
        from public.session_bookings b
        join public.sessions s on s.id = b.session_id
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
        'status', s.state,
        'link', jsonb_build_object('type', 'timetable', 'id', s.id))
        from public.sessions s
        left join public.services sv on sv.id = s.service_id
        left join public.session_rooms r on r.id = s.room_id
       where s.workspace_id = p_workspace_id and v_self
         and public.has_permission(p_workspace_id, 'manageServices')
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
revoke execute on function public.calendar_items(uuid, timestamptz, timestamptz, text[], uuid) from public, anon;

select public.set_deskilo_schema_version(1085);
