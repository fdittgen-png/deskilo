-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notices_dispatch(p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n public.session_notices;
  v_d public.session_notice_deliveries;
  v_b public.session_bookings;
  v_s public.sessions;
  v_reason text;
  v_event uuid;
  v_answers jsonb;
  v_answered int;
  v_passes jsonb;
  v_ending int := 0;
  v_retried int := 0;
  v_reminders int := 0;
  v_sent int := 0;
  v_dropped int := 0;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
  v_one uuid := public.business_job_for();
  v_tells boolean := v_one is null or public.feature_effective(v_one, 'sessionNotices');
  v_remind_until timestamptz := public.business_job_now() + make_interval(mins => (public.setting_value(v_one, 'sessions.reminder_lead_minutes') #>> '{}')::integer);
begin
  v_answers := case when public.business_job_for() is null then public.session_notice_answers() else '{"answered": 0, "failures": []}'::jsonb end;
  v_answered := (v_answers ->> 'answered')::int;
  v_failures := v_answers -> 'failures';
  -- each pass that ends is written on its own; when they cannot even be looked for, the notices that wait are still sent
  begin
    v_passes := public.session_pass_endings_queue(p_limit);
    v_ending := (v_passes ->> 'queued')::int;
    v_failures := v_failures || (v_passes -> 'failures');
  exception when others then
    if public.maintenance_run_ends(sqlstate) then raise; end if;
    v_failures := v_failures || public.maintenance_failure('step', 'pass_endings', sqlstate);
  end;

  for v_d in select * from public.session_notice_deliveries d
              -- a business at rest can neither be told nor marked: its records wait, and take nobody's place
              where d.state = 'retry' and d.next_attempt_at <= now() -- real time: the sending by a provider
                and public.business_job_for() is null and not public.business_at_rest(d.workspace_id)
              order by d.next_attempt_at limit p_limit for update skip locked
  loop
    begin
      select * into v_n from public.session_notices n where n.id = v_d.notice_id;
      if public.session_notice_drop_reason(v_n) is not null then
        update public.session_notice_deliveries set state = 'dropped', next_attempt_at = null where id = v_d.id;
      else
        perform public.session_notice_push(v_d.id);
        v_retried := v_retried + 1;
      end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice_delivery', v_d.id::text, sqlstate);
      -- as long as after a request that could not be queued; a row that cannot be written at all keeps its place
      begin
        update public.session_notice_deliveries set next_attempt_at = now() + make_interval(mins => 2 * greatest(v_d.attempts, 1)) -- real time: the sending by a provider
         where id = v_d.id and state = 'retry';
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;

  -- a reminder the queue lacks: a moved session's next one, or a booking older than the queue. The limit counts what was
  -- queued, so that a booking that fails takes no other's place; the time before the session bounds what is looked at
  for v_b in
    select b.* from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
     cross join lateral (select (public.setting_value(b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int as lead) l
     where b.state = 'booked' and s.state = 'scheduled'
       and s.starts_at > public.business_job_now()
       and (v_one is null or s.workspace_id = v_one and s.starts_at <= v_remind_until)
       and l.lead > 0 and s.starts_at - make_interval(mins => l.lead) <= public.business_job_now()
       and coalesce(b.happened_at, b.created_datetime) < s.starts_at - make_interval(mins => l.lead)
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = b.workspace_id and n.booking_id = b.id and n.kind = 'session_reminder'
                          and n.occasion = public.session_reminder_occasion(s))
       and case when v_one is null then public.feature_effective(b.workspace_id, 'sessionNotices') and not public.business_at_rest(b.workspace_id)
                and public.business_job_serves(b.workspace_id) else v_tells end
     order by s.starts_at
  loop
    exit when v_reminders >= p_limit;
    begin
      perform public.session_reminder_enqueue(v_b);
      v_reminders := v_reminders + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('booking', v_b.id::text, sqlstate);
    end;
  end loop;

  for v_n in select * from public.session_notices q
              -- what was tried was due before; the second condition ends the walk through the index at what is not due yet
              where q.state = 'queued' and q.due_at <= public.business_job_now() and coalesce(q.tried_at, q.due_at) <= public.business_job_now()
                and not public.business_at_rest(q.workspace_id) and public.business_job_serves(q.workspace_id)
              order by coalesce(q.tried_at, q.due_at) limit p_limit for update skip locked
  loop
    begin
      v_reason := public.session_notice_drop_reason(v_n);
      if v_reason is not null then
        update public.session_notices set state = 'dropped', dropped_reason = v_reason, decided_at = public.business_now(v_n.workspace_id) where id = v_n.id;
        v_dropped := v_dropped + 1;
        continue;
      end if;
      select * into v_s from public.sessions s where s.workspace_id = v_n.workspace_id and s.id = v_n.session_id;
      select * into v_b from public.session_bookings b where b.workspace_id = v_n.workspace_id and b.id = v_n.booking_id;
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (v_n.workspace_id, v_n.kind, 'created', v_n.member_id, v_n.member_id,
              jsonb_strip_nulls(jsonb_build_object(
                'notice_id', v_n.id, 'session_id', v_n.session_id, 'booking_id', v_n.booking_id,
                'service_id', v_s.service_id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'revision', v_n.revision,
                'offered_until', case when v_n.kind = 'session_place_offered' then v_b.offered_until end,
                'reason', case when v_n.kind = 'session_called_off' then v_s.state_reason end,
                'paid_back', case when v_n.kind = 'session_called_off' then v_n.facts ? 'paid_kind' end,
                'entitlement_id', v_n.entitlement_id, 'pass', v_n.facts ->> 'pass',
                'valid_until', v_n.facts ->> 'valid_until',
                'request', case when v_n.kind in ('session_request_accepted', 'session_request_declined') then v_n.facts end)
                || public.session_room_notice_entry(v_n)
                || case when v_n.kind = 'session_teacher_account' then v_n.facts else '{}'::jsonb end),
              'applied')
      on conflict ((payload ->> 'notice_id'))
        where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                       'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                       'session_request_accepted', 'session_request_declined', 'session_room_reserved',
                       'session_room_moved', 'session_teacher_account')
        do nothing
      returning id into v_event;
      insert into public.session_notice_deliveries (workspace_id, notice_id, member_id, kind, channel, revision, state, event_id)
      values (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'feed', v_n.revision, 'delivered', v_event),
             (v_n.workspace_id, v_n.id, v_n.member_id, v_n.kind, 'push', v_n.revision, 'pending', v_event)
      on conflict (workspace_id, notice_id, member_id, kind, channel) do nothing;
      update public.session_notices set state = 'sent', event_id = v_event, delivered_at = public.business_now(v_n.workspace_id), decided_at = public.business_now(v_n.workspace_id)
       where id = v_n.id;
      select * into v_d from public.session_notice_deliveries d
       where d.workspace_id = v_n.workspace_id and d.notice_id = v_n.id and d.channel = 'push';
      perform public.session_notice_push(v_d.id);
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice', v_n.id::text, sqlstate);
      -- its next turn comes after those that wait; a row that cannot be written at all keeps its place
      begin
        update public.session_notices set tried_at = public.business_now(v_n.workspace_id) where id = v_n.id;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
      end;
    end;
  end loop;

  perform public.maintenance_run_keep('session-notices', v_started, v_answered + v_ending + v_retried + v_reminders + v_sent + v_dropped, v_failures);
  return jsonb_build_object('answered', v_answered, 'retried', v_retried, 'reminders_queued', v_reminders,
                            'sent', v_sent, 'dropped', v_dropped);
end;
$function$
