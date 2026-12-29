-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A job of the database goes on after a record that cannot be done, keeps what is stuck and since when, and the sweep of the
-- files without an original gets round to every file.
--
-- Each job that goes through records takes each one in a savepoint of its own. One that fails is undone whole, its notices
-- included, and stands in maintenance_runs with a reason word until a run gets it done; the others are done. Two runs that
-- meet leave the record to the next run. A server without memory or a cancelled call ends the run.
-- What a job does, when it runs and what its function answers stay as they were. A person who asks for the reminders of
-- one business still gets the failure itself.
-- An app of the last release calls the same functions with the same arguments and gets the same answers.

-- No person reads a row of the two tables that get columns here: they have no grant, so the new columns need none.
-- audience: all row readers

-- ── 1. the record of the jobs ───────────────────────────────────────────────────────────────────────────────────────
alter table public.maintenance_runs add column repeats integer not null default 0 check (repeats >= 0);
comment on column public.maintenance_runs.repeats is
  'How many later runs found the same records stuck, or none again: they renew this row and write no other.';
comment on table public.maintenance_runs is
  'What the jobs of the installation did, one row per job and set of stuck records, as the page of the installation shows it. job: the name of the job without deskilo-. started_at: when the first run of the row began. finished_at: when the last run that did something or found something stuck ended. repeats: how many further runs the row stands for. counts: done, over all runs of the row, and failed, at the last one (the sweep of invoice originals counts candidates and removed, one row per run). failures: [{item, reason, since}], the kind and the id of each record that is stuck, a reason word and the start of the run that found it first; [] when nothing is stuck. A run with nothing to do and nothing stuck writes nothing, so the time of a quiet run and a run that failed as a whole stand in cron.job_run_details alone. No client reads the table.';

-- The reason word for the code of an error: what the operator reads instead of a message, which could name a person.
create function public.maintenance_reason(p_sqlstate text)
returns text language sql immutable set search_path = public as $function$
  select case
    when public.billing_run_collided(p_sqlstate) then 'met_another_run'
    when p_sqlstate like 'DK%' or p_sqlstate = 'P0001' then 'refused'
    when left(p_sqlstate, 2) in ('23', '27', '44') then 'broken_rule'
    when left(p_sqlstate, 2) = '22' then 'bad_value'
    when p_sqlstate = '42501' or left(p_sqlstate, 2) = '28' then 'not_allowed'
    else 'other' end
$function$;
revoke execute on function public.maintenance_reason(text) from public, anon, authenticated;
comment on function public.maintenance_reason(text) is
  'The reason word for the code of an error: refused, broken_rule, bad_value, not_allowed, other, or met_another_run for a collision.';

-- Whether an error is no fault of the record: the server is short of memory or room, or the call was cancelled.
create function public.maintenance_run_ends(p_sqlstate text)
returns boolean language sql immutable set search_path = public as $function$
  select left(p_sqlstate, 2) in ('53', '57')
$function$;
revoke execute on function public.maintenance_run_ends(text) from public, anon, authenticated;
comment on function public.maintenance_run_ends(text) is
  'Whether an error ends the whole run of a job: no memory or room on the server, or a cancelled call.';

-- One failure for the record. The code goes to the log of the server, where whoever looks for the cause finds it.
create function public.maintenance_failure(p_kind text, p_id text, p_sqlstate text)
returns jsonb language plpgsql set search_path = public as $function$
begin
  raise log 'a job could not do % % (%)', p_kind, p_id, p_sqlstate;
  return jsonb_build_object('item', p_kind || ':' || p_id, 'reason', public.maintenance_reason(p_sqlstate));
end;
$function$;
revoke execute on function public.maintenance_failure(text, text, text) from public, anon, authenticated;
comment on function public.maintenance_failure(text, text, text) is
  'One record a job could not do, for its record: the kind and the id, never a name or an amount, and the reason word.';

-- Keeps what a run of a job did and what is stuck. The same records stuck for the same reasons as in the latest row renew
-- it; another set, the empty one too, is a new row. Each failure keeps the time since when it stands.
create function public.maintenance_run_keep(p_job text, p_started_at timestamptz, p_done integer, p_failures jsonb)
returns void language plpgsql security definer set search_path = public as $function$
declare
  v_last public.maintenance_runs;
  v_failures jsonb;
  v_finished timestamptz;
begin
  -- two runs of one job at once keep their records one after the other
  perform pg_advisory_xact_lock(hashtextextended('maintenance_run_keep:' || p_job, 0));
  select * into v_last from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1;
  -- the latest row is the one that finished last, also when the clock of the server was put back between two runs
  v_finished := greatest(clock_timestamp(), v_last.finished_at + make_interval(secs => 0.000001));
  -- a record that only met another run was not tried: what stood about it still stands, and it is no failure of its own
  select coalesce(jsonb_agg(jsonb_build_object('item', x.item, 'reason', x.reason, 'since', x.since) order by x.item collate "C"), '[]'::jsonb)
    into v_failures
    from (select distinct on (f.item) f.item, case when f.met then b.reason else f.reason end as reason,
                 coalesce(b.since, to_jsonb(p_started_at)) as since
            from (select e ->> 'item' as item, e ->> 'reason' as reason, e ->> 'reason' = 'met_another_run' as met, n
                    from jsonb_array_elements(p_failures) with ordinality t(e, n)) f
            left join (select e ->> 'item' as item, e ->> 'reason' as reason, e -> 'since' as since
                         from jsonb_array_elements(coalesce(v_last.failures, '[]'::jsonb)) t(e)) b on b.item = f.item
           where not f.met or b.item is not null
           order by f.item, f.met, f.n) x;
  if v_last.id is not null and v_last.failures = v_failures then
    if p_done > 0 or v_failures <> '[]'::jsonb then
      update public.maintenance_runs r
         set finished_at = v_finished, repeats = r.repeats + 1,
             counts = jsonb_build_object('done', coalesce((r.counts ->> 'done')::bigint, 0) + p_done,
                                         'failed', jsonb_array_length(v_failures))
       where r.id = v_last.id;
    end if;
  elsif p_done > 0 or v_failures <> '[]'::jsonb or v_last.id is not null then
    insert into public.maintenance_runs (job, started_at, finished_at, counts, failures)
    values (p_job, p_started_at, v_finished,
            jsonb_build_object('done', p_done, 'failed', jsonb_array_length(v_failures)), v_failures);
  end if;
end;
$function$;
revoke execute on function public.maintenance_run_keep(text, timestamptz, integer, jsonb) from public, anon, authenticated;
comment on function public.maintenance_run_keep(text, timestamptz, integer, jsonb) is
  'Keeps what a run of a job did and which records are stuck: renews the latest row of the job while the same records are stuck, else writes a new one.';

-- ── 2. money ────────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0334: 63 of 113 lines change
create or replace function public.sweep_payment_reminders(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws record;
  v_inv record;
  v_state jsonb;
  v_level int;
  v_owner uuid;
  v_event_id uuid;
  v_reminder_id uuid;
  v_intent_id uuid;
  v_total int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then
      raise exception 'workspace required' using errcode = 'DKX13', detail = 'request';
    end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;

  for v_ws in
    select w.id, w.feature_flags, w.dunning_rules, w.timezone
      from public.workspaces w
     where p_workspace_id is null or w.id = p_workspace_id
     order by w.id
  loop
    begin
      -- automation is an explicit choice of the owner, never a default
      continue when not public.feature_effective_in(v_ws.feature_flags, 'paymentReminders')
                 or not coalesce((v_ws.dunning_rules ->> 'automatic')::boolean, false);
      if p_workspace_id is null then
        -- what every invoice of the business reads: unreadable, it is one failure of the business and not one of each invoice
        perform (v_ws.dunning_rules ->> 'levels')::int, (v_ws.dunning_rules ->> 'between_days')::int,
                now() at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC');
      end if;
    exception when others then
      if p_workspace_id is not null or public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('business', v_ws.id::text, sqlstate);
      continue;
    end;
    select id into v_owner from public.members
      where workspace_id = v_ws.id and is_owner and status = 'active'
      limit 1;
    if v_owner is null then continue; end if;

    for v_inv in
      select i.id, i.number, i.member_id, i.issued_at, i.currency
        from public.invoices i
       where i.workspace_id = v_ws.id
         and i.voided_at is null
         and i.total_cents > 0
         and i.settled_by_invoice_id is null
    loop
      begin
        -- the same lock as the manual path, per invoice; the state is
        -- read after it, so a concurrent sweep sees the level just sent.
        perform 1 from public.invoices where id = v_inv.id for update;
        v_state := public.invoice_dunning_state_core(v_inv.id, now());
        if not coalesce((v_state ->> 'automatic_allowed')::boolean, false) then continue; end if;
        v_level := (v_state ->> 'level_due')::int;

        insert into public.invoice_reminders (workspace_id, invoice_id, by_name, automatic, level)
        values (v_ws.id, v_inv.id, '', true, v_level)
        returning id into v_reminder_id;
        insert into public.reminder_intents
          (workspace_id, invoice_id, reminder_id, level, origin, collectible_cents, currency)
        values (v_ws.id, v_inv.id, v_reminder_id, v_level, 'automatic',
                (v_state ->> 'collectible_cents')::int, v_inv.currency)
        returning id into v_intent_id;

        insert into public.events
          (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
        values
          (v_ws.id, 'invoice_reminder', 'created', v_owner, v_inv.member_id,
           jsonb_build_object(
             'invoice_id', v_inv.id,
             'number', v_inv.number,
             'level', v_level,
             'levels', (v_state ->> 'levels')::int,
             'amount_cents', (v_state ->> 'collectible_cents')::int,
             'currency', v_inv.currency,
             'issued_at', v_inv.issued_at,
             'due_on', v_state -> 'due_on',
             'phase', v_state ->> 'phase',
             'days_overdue', v_state -> 'days_overdue',
             'intent_id', v_intent_id,
             'automatic', true),
           'applied')
        returning id into v_event_id;

        perform public.reminder_queue_push(v_intent_id, v_event_id);
        v_total := v_total + 1;
      exception when others then
        if p_workspace_id is not null or public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('invoice', v_inv.id::text, sqlstate);
      end;
    end loop;
  end loop;
  -- the run of all businesses keeps its record; a person who asks for one business gets the failure itself
  if p_workspace_id is null then
    perform public.maintenance_run_keep('payment-reminders', v_started, v_total, v_failures);
  end if;
  return v_total;
end;
$function$;
revoke execute on function public.sweep_payment_reminders(uuid) from public, anon;
grant execute on function public.sweep_payment_reminders(uuid) to authenticated;

-- restates 0631
create or replace function public.reconcile_reminder_attempts()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_a record;
  v_resp record;
  v_outcome text;
  v_detail text;
  v_count int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_a in
    select a.* from public.reminder_attempts a
     where a.outcome = 'queued'
       and not exists (select 1 from public.reminder_attempts b
                        where b.intent_id = a.intent_id and b.channel = a.channel
                          and b.outcome <> 'queued' and b.at >= a.at)
     order by a.at
     for update skip locked
  loop
    begin
      select r.status_code, r.timed_out, r.error_msg, r.content into v_resp
        from net._http_response r where r.id = v_a.net_request_id;
      if not found then
        if v_a.at > now() - make_interval(hours => 1) then continue; end if;
        v_outcome := 'unknown';
        v_detail := 'the push queue gave no answer within an hour';
      elsif v_resp.status_code = 202 then
        v_outcome := 'unknown';
        v_detail := 'the push request was accepted; device delivery is not disclosed';
      elsif v_resp.status_code between 200 and 299
            and coalesce(v_resp.content, '') ~ '"sent"\s*:\s*[1-9]' then
        v_outcome := 'provider_accepted';
        v_detail := 'the push service accepted it for at least one device; not proof of receipt';
      elsif v_resp.status_code between 200 and 299 then
        v_outcome := 'failed';
        v_detail := 'no device could receive it';
      else
        v_outcome := 'failed';
        v_detail := 'the push request failed';
      end if;
      insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, net_request_id, detail)
      values (v_a.workspace_id, v_a.intent_id, v_a.channel, v_outcome, v_a.net_request_id, v_detail);
      update public.reminder_intents set status = v_outcome
       where id = v_a.intent_id and status in ('prepared', 'queued');
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('reminder_attempt', v_a.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('reminder-reconcile', v_started, v_count, v_failures);
  return v_count;
end $function$;
revoke execute on function public.reconcile_reminder_attempts() from public, anon, authenticated;

-- restates 0863
create or replace function public.einvoice_sweep()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_window interval := make_interval(mins => (public.setting_value(null, 'einvoice.stuck_attempt_minutes') #>> '{}')::int);
  v_expired integer := 0;
  v_n integer;
  v_told integer := 0;
  r record;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- one transmission at a time: one that cannot be written keeps no other from being looked at
  for r in
    select t.id from public.invoice_transmissions t
     where t.phase = 'sent' and t.deadline is not null and t.deadline < now()
     order by t.workspace_id, t.id
  loop
    begin
      update public.invoice_transmissions set phase = 'uncertain'
       where id = r.id and phase = 'sent' and deadline is not null and deadline < now();
      get diagnostics v_n = row_count;
      v_expired := v_expired + v_n;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('transmission', r.id::text, sqlstate);
    end;
  end loop;
  for r in
    select t.id from public.invoice_transmissions t
     where t.phase = 'uncertain'
        or (t.phase = 'prepared' and t.modified_datetime < now() - v_window)
     order by t.workspace_id, t.id
  loop
    begin
      if public.einvoice_unknown_notice(r.id) then v_told := v_told + 1; end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('transmission', r.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('einvoice-sweep', v_started, v_expired + v_told, v_failures);
  return jsonb_build_object('expired', v_expired, 'told', v_told);
end;
$function$;
revoke execute on function public.einvoice_sweep() from public, anon, authenticated;

-- ── 3. the studio ───────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1097
create or replace function public.session_attendance_close_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_cost text;
  v_closed int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_s in
    select s.* from public.sessions s
     where s.state = 'scheduled'
       and s.ends_at + public.session_setting_minutes(s.workspace_id, 'sessions.attendance_close_minutes') < now()
     order by s.ends_at, s.id
     for update skip locked
  loop
    begin
      for v_b in
        select * from public.session_bookings b
         where b.session_id = v_s.id and b.state in ('booked', 'held', 'no_show')
         order by b.id for update
      loop
        select r.rules ->> 'no_show_cost' into v_cost from public.session_rule_versions r
         where r.workspace_id = v_s.workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
        update public.session_bookings set state = 'no_show', held_until = null where id = v_b.id;
        if coalesce(v_cost, 'credit') = 'nothing' then
          perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
        end if;
      end loop;
      update public.sessions set state = 'completed' where id = v_s.id;
      v_closed := v_closed + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('session', v_s.id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-attendance', v_started, v_closed, v_failures);
  return v_closed;
end;
$function$;
revoke execute on function public.session_attendance_close_tick() from public, anon, authenticated;

-- restates 1297
create or replace function public.session_offers_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_rules jsonb;
  v_lapsed int := 0;
  v_called int := 0;
  v_id uuid;
  v_n int;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_s in select s.* from public.sessions s
              where s.state = 'scheduled'
                and exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state = 'offered'
                                                                      and b.offered_until <= now())
              order by s.id
  loop
    v_id := v_s.id;
    v_n := 0;
    begin
      perform 1 from public.sessions s where s.id = v_s.id for update;
      for v_b in select * from public.session_bookings b
                  where b.session_id = v_s.id and b.state = 'offered' and b.offered_until <= now() for update
      loop
        update public.session_bookings
           set state = 'cancelled', offered_until = null, cancelled_at = now(), cancelled_late = false
         where id = v_b.id;
        v_n := v_n + 1;
        perform public.session_promote_first(v_s.workspace_id, v_s.id);
      end loop;
      -- counted when the class is through: what an undone one counted is undone with it
      v_lapsed := v_lapsed + v_n;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('session', v_id::text, sqlstate);
    end;
  end loop;
  for v_s in select s.* from public.sessions s where s.state = 'scheduled' and s.starts_at > now() order by s.id
  loop
    v_id := v_s.id;
    begin
      v_rules := public.session_booking_rules(v_s.workspace_id, v_s.service_id);
      continue when (v_rules ->> 'min_participants')::int = 0
                 or now() < v_s.starts_at - make_interval(hours => (v_rules ->> 'min_check_hours')::int);
      select * into v_s from public.sessions s where s.id = v_s.id for update;
      continue when v_s.state <> 'scheduled'
                 or (select count(*) from public.session_bookings b where b.session_id = v_s.id
                                                                         and b.state in ('booked', 'held', 'attended'))
                    >= (v_rules ->> 'min_participants')::int;
      update public.sessions set state = 'cancelled', state_reason = 'below_minimum' where id = v_s.id;
      for v_b in select * from public.session_bookings b
                  where b.session_id = v_s.id and b.state <> 'cancelled' for update
      loop
        update public.session_bookings
           set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
               cancelled_at = now(), cancelled_late = false
         where id = v_b.id;
        perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
        perform public.session_enrolment_follow(v_b.enrolment_id, 'business');
        if public.session_course_keeps_invoice(v_b.id) then
          v_b.paid_kind := null;
        end if;
        perform public.session_notice(v_b, 'session_called_off', v_s.id::text);
      end loop;
      v_called := v_called + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('session', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-offers', v_started, v_lapsed + v_called, v_failures);
  return jsonb_build_object('offers_lapsed', v_lapsed, 'sessions_called_off', v_called);
end;
$function$;
revoke execute on function public.session_offers_tick() from public, anon, authenticated;

-- restates 1257
create or replace function public.session_join_requests_lapse_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_join_requests;
  v_count int := 0;
  v_id uuid;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_r in select * from public.session_join_requests r
              where r.state = 'requested' and r.lapses_at <= now() order by r.lapses_at, r.id
  loop
    v_id := v_r.id;
    begin
      v_r := public.session_join_request_lock(v_r);
      continue when v_r.state <> 'requested';
      update public.session_join_requests set state = 'lapsed', decided_at = now() where id = v_r.id returning * into v_r;
      update public.session_join_requests set event_id = public.session_join_audit(v_r, null) where id = v_r.id;
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('join_request', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-join-requests', v_started, v_count, v_failures);
  return v_count;
end;
$function$;
revoke execute on function public.session_join_requests_lapse_tick() from public, anon, authenticated;

-- restates 1186
create or replace function public.session_deposit_holds_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_lapsed int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_id in select d.id from public.session_deposits d where d.state = 'held' and d.hold_until <= now() order by d.hold_until, d.id
  loop
    begin
      if public.session_deposit_lapse(v_id) then
        v_lapsed := v_lapsed + 1;
      end if;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('deposit', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('session-deposit-holds', v_started, v_lapsed, v_failures);
  return jsonb_build_object('holds_lapsed', v_lapsed);
end;
$function$;
revoke execute on function public.session_deposit_holds_tick() from public, anon, authenticated;

-- restates 1265
create or replace function public.session_place_purchase_holds_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_lapsed int := 0;
  v_failed int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_id in select d.id from public.session_place_purchases d where d.state = 'held' and d.hold_until <= now()
               order by d.hold_until, d.id
  loop
    -- each hold in its own block: one that cannot be let go stays held for the next minute's run and never keeps the
    -- holds of other people, or of other businesses, from ending
    begin
      if public.session_place_purchase_lapse(v_id, false) then
        v_lapsed := v_lapsed + 1;
      end if;
    -- a refusal (every DK code), a broken constraint or a value that does not fit belongs to this hold alone. A deadlock
    -- or a server short of memory is no fault of the hold: it ends the run, and the next minute tries them all again
    exception when sqlstate 'DK000' or plpgsql_error or integrity_constraint_violation or data_exception
                or insufficient_privilege then
      v_failed := v_failed + 1;
      v_failures := v_failures || public.maintenance_failure('place_purchase', v_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('class-purchase-holds', v_started, v_lapsed, v_failures);
  return jsonb_build_object('holds_lapsed', v_lapsed, 'holds_failed', v_failed);
end;
$function$;
revoke execute on function public.session_place_purchase_holds_tick() from public, anon, authenticated;

-- The answers of the push function, each delivery on its own: how many were written down, and which could not be.
create function public.session_notice_answers()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_notice_deliveries;
  v_a public.session_notice_attempts;
  v_resp record;
  v_json jsonb;
  v_outcome text;
  v_detail text;
  v_count int := 0;
  v_failures jsonb := '[]'::jsonb;
begin
  for v_d in select * from public.session_notice_deliveries d where d.state = 'queued' order by d.id for update skip locked
  loop
    begin
      select * into v_a from public.session_notice_attempts a
       where a.delivery_id = v_d.id and a.outcome = 'queued' order by a.attempt desc limit 1;
      continue when v_a.id is null;
      select r.status_code, r.timed_out, r.content into v_resp from net._http_response r where r.id = v_a.net_request_id;
      v_json := null;
      if not found then
        -- pg_net keeps an answer for six hours; one not there after an hour will not come
        continue when v_a.at > now() - make_interval(hours => 1);
        v_outcome := 'unknown';
        v_detail := 'the push queue gave no answer within an hour; not sent again';
      elsif coalesce(v_resp.timed_out, false) or v_resp.status_code is null then
        v_outcome := 'unknown';
        v_detail := 'the push request timed out after it left; it may have reached the devices and is not sent again';
      elsif v_resp.status_code between 200 and 299 then
        begin
          v_json := v_resp.content::jsonb;
        exception when invalid_text_representation then
          v_json := null;
        end;
        if coalesce((v_json ->> 'sent')::int, 0) > 0 then
          v_outcome := 'provider_accepted';
          v_detail := 'the push service accepted it for at least one device; not proof of receipt';
        elsif coalesce((v_json ->> 'unknown')::int, 0) > 0 then
          v_outcome := 'unknown';
          v_detail := 'the push service gave no answer for a device; not sent again';
        elsif coalesce((v_json ->> 'retryable')::int, 0) > 0 then
          v_outcome := 'retryable';
          v_detail := 'the push service asked to try again later';
        elsif v_json ? 'devices' then
          v_outcome := 'failed';
          v_detail := 'no device could receive it';
        else
          v_outcome := 'unknown';
          v_detail := 'the push function answered without counts';
        end if;
      elsif v_resp.status_code = 429 or v_resp.status_code >= 500 then
        v_outcome := 'retryable';
        v_detail := 'the push request failed for now';
      else
        v_outcome := 'failed';
        v_detail := 'the push request was refused';
      end if;
      insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id, detail)
      values (v_d.workspace_id, v_d.id, v_a.attempt, v_outcome, v_a.net_request_id, v_detail)
      on conflict (delivery_id, attempt, outcome) do nothing;
      update public.session_notice_deliveries
         set state = case when v_outcome <> 'retryable' then v_outcome
                          when v_a.attempt < 3 then 'retry' else 'failed' end,
             next_attempt_at = case when v_outcome = 'retryable' and v_a.attempt < 3
                                    then now() + make_interval(mins => 2 * v_a.attempt) end
       where id = v_d.id;
      v_count := v_count + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice_delivery', v_d.id::text, sqlstate);
    end;
  end loop;
  return jsonb_build_object('answered', v_count, 'failures', v_failures);
end;
$function$;
revoke execute on function public.session_notice_answers() from public, anon, authenticated;
comment on function public.session_notice_answers() is
  'Writes down the answers of the push function for the session notices it was given: how many, and which could not be written.';

-- restates 1166
create or replace function public.session_notice_reconcile()
returns integer language sql security definer set search_path = public as $function$
  select (public.session_notice_answers() ->> 'answered')::integer
$function$;
revoke execute on function public.session_notice_reconcile() from public, anon, authenticated;

-- restates 1257: 78 of 131 lines change
create or replace function public.session_notices_dispatch(p_limit integer DEFAULT 200)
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
  v_ending int := 0;
  v_retried int := 0;
  v_reminders int := 0;
  v_sent int := 0;
  v_dropped int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  v_answers := public.session_notice_answers();
  v_answered := (v_answers ->> 'answered')::int;
  v_failures := v_answers -> 'failures';
  -- one statement for all passes that end: when it fails, the notices that wait are still sent
  begin
    v_ending := public.session_pass_endings_queue(p_limit);
  exception when others then
    if public.maintenance_run_ends(sqlstate) then raise; end if;
    v_failures := v_failures || public.maintenance_failure('step', 'pass_endings', sqlstate);
  end;

  for v_d in select * from public.session_notice_deliveries d
              where d.state = 'retry' and d.next_attempt_at <= now()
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
    end;
  end loop;

  -- a reminder the queue lacks: a moved session's next one, or a booking older than the queue
  for v_b in
    select b.* from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
     cross join lateral (select (public.setting_value(b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int as lead) l
     where b.state = 'booked' and s.state = 'scheduled'
       and s.starts_at > now()
       and l.lead > 0 and s.starts_at - make_interval(mins => l.lead) <= now()
       and b.created_datetime < s.starts_at - make_interval(mins => l.lead)
       and not exists (select 1 from public.session_notices n
                        where n.workspace_id = b.workspace_id and n.booking_id = b.id and n.kind = 'session_reminder'
                          and n.occasion = public.session_reminder_occasion(s))
       and public.feature_effective(b.workspace_id, 'sessionNotices')
     order by s.starts_at limit p_limit
  loop
    begin
      perform public.session_reminder_enqueue(v_b);
      v_reminders := v_reminders + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('booking', v_b.id::text, sqlstate);
    end;
  end loop;

  for v_n in select * from public.session_notices q
              where q.state = 'queued' and q.due_at <= now()
              order by q.due_at limit p_limit for update skip locked
  loop
    begin
      v_reason := public.session_notice_drop_reason(v_n);
      if v_reason is not null then
        update public.session_notices set state = 'dropped', dropped_reason = v_reason, decided_at = now() where id = v_n.id;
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
      update public.session_notices set state = 'sent', event_id = v_event, delivered_at = now(), decided_at = now()
       where id = v_n.id;
      select * into v_d from public.session_notice_deliveries d
       where d.workspace_id = v_n.workspace_id and d.notice_id = v_n.id and d.channel = 'push';
      perform public.session_notice_push(v_d.id);
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('notice', v_n.id::text, sqlstate);
    end;
  end loop;

  perform public.maintenance_run_keep('session-notices', v_started, v_answered + v_ending + v_retried + v_reminders + v_sent + v_dropped, v_failures);
  return jsonb_build_object('answered', v_answered, 'retried', v_retried, 'reminders_queued', v_reminders,
                            'sent', v_sent, 'dropped', v_dropped);
end;
$function$;
revoke execute on function public.session_notices_dispatch(integer) from public, anon, authenticated;

-- ── 4. the stock ────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0873
create or replace function public.stock_cycle_counts_due(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  p record;
  v_task uuid;
  v_today date;
  v_n integer := 0;
  v_lines integer;
  v_ws uuid;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for p in
    select * from public.stock_count_plans pl
     where pl.active and (p_workspace_id is null or pl.workspace_id = p_workspace_id)
       and public.feature_effective(pl.workspace_id, 'stockCycleCounts')
     order by pl.workspace_id, pl.id
     for update skip locked
  loop
    v_today := public.workspace_today(p.workspace_id);
    if p.next_due_on > v_today then continue; end if;
    -- a plan that fails does not stop the others: its own savepoint, and the failure is kept
    begin
      v_task := null;
      insert into public.stock_count_tasks (workspace_id, plan_id, due_on) values (p.workspace_id, p.id, p.next_due_on)
      on conflict (plan_id, due_on) do nothing
      returning id into v_task;
      if v_task is not null then
        insert into public.stock_count_task_lines (workspace_id, task_id, item_id, variant_id, lot_id, location_id)
        select p.workspace_id, v_task, s.item_id, s.variant_id, s.lot_id, s.location_id from public.stock_cycle_scope_lines(p.id) s
        on conflict do nothing;
        get diagnostics v_lines = row_count;
        if v_lines = 0 then
          update public.stock_count_tasks set state = 'complete', completed_at = now() where id = v_task;
        end if;
      end if;
      -- the plan moves on: every n days from the due day (never into the past), or once
      update public.stock_count_plans
         set next_due_on = case when p.interval_days is null then p.next_due_on
                                else greatest(p.next_due_on + p.interval_days, v_today + 1) end,
             active = p.interval_days is not null
       where id = p.id;
      if v_task is not null then v_n := v_n + 1; end if;
    exception when others then
      if left(sqlstate, 2) in ('40', '53') or sqlstate = '55P03' then raise; end if;
      if p_workspace_id is null then
        v_failures := v_failures || public.maintenance_failure('count_plan', p.id::text, sqlstate);
      else
        -- the record is the one of the run of all businesses: a run of one only says it
        raise warning 'the cycle count plan % was not run (%)', p.id, sqlstate;
      end if;
    end;
  end loop;
  if p_workspace_id is not null then
    perform public.stock_cycle_counts_alert(p_workspace_id);
    return v_n;
  end if;
  -- who is late is told business by business
  for v_ws in select distinct t.workspace_id from public.stock_count_tasks t where t.state = 'open' order by 1
  loop
    begin
      perform public.stock_cycle_counts_alert(v_ws);
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('business', v_ws::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('stock-cycle-counts', v_started, v_n, v_failures);
  return v_n;
end;
$function$;
revoke execute on function public.stock_cycle_counts_due(uuid) from public, anon, authenticated;

-- ── 5. the linked installations ─────────────────────────────────────────────────────────────────────────────────────
-- restates 0579: 74 of 119 lines change
create or replace function public.identity_status_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.identity_status_outbox;
  v_target public.enrolled_installations;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.identity_status_outbox
                  where state = 'sent' order by issued_at for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          -- No answer yet; pg_net answers or times out well within a minute.
          if v_row.last_attempt_at < now() - v_wait then
            update public.identity_status_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.identity_status_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.identity_status_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.identity_status_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.identity_status_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered: every older assertion has lapsed with it
  update public.identity_status_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  for v_row in select * from public.identity_status_outbox
                where state = 'pending' order by issued_at limit 200 for update skip locked loop
    begin
      select * into v_target from public.enrolled_installations
       where installation_id = v_row.target_installation_id;
      if not coalesce(v_target.enabled, false) then
        update public.identity_status_outbox set state = 'refused', outcome = 'target_revoked'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('identity_status',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.identity_status_outbox set outcome = 'no_outbound_key'
         where event_id = v_row.event_id;
        continue;
      end;
      update public.identity_status_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_target.origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_target.publishable_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('identity_status', v_row.event_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('identity-status-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.identity_status_drain() from public, anon, authenticated;

-- restates 0880
create or replace function public.identity_status_reissue()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_row record;
  v_target uuid;
  v_count int := 0;
  v_n int;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  for v_row in
    select s.subject, s.status
      from (select distinct on (o.subject) o.subject, o.status, o.issued_at
              from public.identity_status_outbox o
             order by o.subject, o.revision desc) s
     where s.issued_at <= now() - v_every and s.status in ('suspended', 'erased')
  loop
    v_n := 0;
    begin
      if v_row.status = 'suspended' then
        -- while the person is still suspended, to every installation they are linked to
        perform 1 from auth.users u
         where u.id = v_row.subject::uuid and u.deleted_at is null and u.banned_until > now() for share;
        if found then
          for v_target in select t from public.identity_status_linked_targets(v_row.subject::uuid) t
                           where not exists (select 1 from public.identity_status_outbox w
                                              where w.subject = v_row.subject and w.target_installation_id = t
                                                and w.state in ('pending', 'sent') and w.valid_until > now()) loop
            v_n := v_n + public.identity_status_issue_one(v_row.subject, 'suspended', v_target);
          end loop;
        end if;
      else
        -- an erasure goes on to each installation that is enrolled, has not acknowledged it or
        -- refused it for good, and has no issue still waiting
        for v_target in select distinct o.target_installation_id from public.identity_status_outbox o
                         where o.subject = v_row.subject and o.status = 'erased'
                           and exists (select 1 from public.enrolled_installations e
                                        where e.installation_id = o.target_installation_id and e.enabled)
                           and not exists (select 1 from public.identity_status_outbox d
                                            where d.subject = o.subject and d.status = 'erased'
                                              and d.target_installation_id = o.target_installation_id
                                              and (d.state in ('delivered', 'refused')
                                                   or (d.state in ('pending', 'sent') and d.valid_until > now()))) loop
          v_n := v_n + public.identity_status_issue_one(v_row.subject, 'erased', v_target);
        end loop;
      end if;
      v_count := v_count + v_n;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('person', v_row.subject, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('identity-status-reissue', v_started, v_count, v_failures);
  return v_count;
end;
$function$;
revoke execute on function public.identity_status_reissue() from public, anon, authenticated;

-- restates 0579
create or replace function public.membership_fact_reconcile()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_issuer text;
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_pair record;
  v_state public.membership_fact_state;
  v_changed int := 0;
  v_renewed int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  select issuer into v_issuer from public.identity_authority where kind = 'oidc';
  if v_issuer is null then
    return jsonb_build_object('changed', 0, 'renewed', 0, 'authority', 'native');
  end if;
  for v_pair in
    select m.workspace_id, m.user_id from public.members m
      join public.identity_bindings b on b.local_user_id = m.user_id
       and b.installation_id = public.installation_id() and b.issuer = v_issuer
    union
    select split_part(s.network_id, ':', 2)::uuid, b.local_user_id
      from public.membership_fact_state s
      join public.identity_bindings b on b.issuer = s.issuer and b.subject = s.subject
       and b.installation_id = public.installation_id()
     where s.issuer = v_issuer and s.status <> 'tombstone' loop
    begin
      v_changed := v_changed + public.membership_fact_produce(v_pair.workspace_id, v_pair.user_id);
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership', v_pair.workspace_id || ':' || v_pair.user_id, sqlstate);
    end;
  end loop;
  for v_state in select s.* from public.membership_fact_state s
                  where s.issuer = v_issuer and s.status <> 'tombstone'
                    and not exists (select 1 from public.identity_bindings b
                                     where b.issuer = s.issuer and b.subject = s.subject
                                       and b.installation_id = public.installation_id()) loop
    begin
      update public.membership_fact_state
         set revision = nextval('public.membership_fact_revision'), status = 'tombstone',
             last_asserted_at = null
       where issuer = v_state.issuer and subject = v_state.subject and network_id = v_state.network_id
      returning * into v_state;
      v_changed := v_changed + public.membership_fact_enqueue(v_state);
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_fact', md5(v_state.issuer || ' ' || v_state.subject || ' ' || v_state.network_id), sqlstate);
    end;
  end loop;
  for v_state in select s.* from public.membership_fact_state s
                  where s.issuer = v_issuer
                    and ((s.status <> 'tombstone'
                          and (s.last_asserted_at is null or s.last_asserted_at <= now() - v_every))
                         or (s.status = 'tombstone' and s.last_asserted_at is null)) loop
    begin
      v_renewed := v_renewed + public.membership_fact_enqueue(v_state);
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_fact', md5(v_state.issuer || ' ' || v_state.subject || ' ' || v_state.network_id), sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('membership-fact-reconcile', v_started, v_changed + v_renewed, v_failures);
  return jsonb_build_object('changed', v_changed, 'renewed', v_renewed);
end;
$function$;
revoke execute on function public.membership_fact_reconcile() from public, anon, authenticated;

-- restates 0579: 71 of 119 lines change
create or replace function public.membership_fact_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.membership_fact_outbox;
  v_home record;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.membership_fact_outbox
                  where state = 'sent' order by asserted_at for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          if v_row.last_attempt_at < now() - v_wait then
            update public.membership_fact_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.membership_fact_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.membership_fact_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.membership_fact_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.membership_fact_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered, and what can no longer matter
  update public.membership_fact_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  delete from public.membership_fact_outbox
   where state in ('delivered', 'refused', 'expired') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  select * into v_home from public.membership_fact_home();
  for v_row in select * from public.membership_fact_outbox
                where state = 'pending' order by asserted_at limit public.membership_fact_drain_batch() for update skip locked loop
    begin
      if v_row.target_installation_id is distinct from v_home.home_installation_id then
        update public.membership_fact_outbox set state = 'refused', outcome = 'home_changed'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('membership_fact',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.membership_fact_outbox set outcome = 'no_outbound_key'
         where event_id = v_row.event_id;
        continue;
      end;
      update public.membership_fact_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_home.home_origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_home.home_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_fact', v_row.event_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('membership-fact-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.membership_fact_drain() from public, anon, authenticated;

-- restates 0579: 71 of 119 lines change
create or replace function public.membership_snapshot_drain()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.membership_snapshot_outbox;
  v_home record;
  v_code int;
  v_content text;
  v_timed_out boolean;
  v_found int;
  v_outcome text;
  v_first text;
  v_wait interval := public.federation_answer_wait();
  v_headers jsonb;
  v_sent int := 0;
  v_settled int := 0;
  v_started timestamptz := clock_timestamp();
  v_failures jsonb := '[]'::jsonb;
begin
  -- 1. the answers to earlier attempts
  if to_regclass('net._http_response') is not null then
    for v_row in select * from public.membership_snapshot_outbox
                  where state = 'sent' order by asserted_at, page for update skip locked loop
      begin
        execute 'select status_code, content, timed_out from net._http_response where id = $1'
          into v_code, v_content, v_timed_out using v_row.net_request_id;
        get diagnostics v_found = row_count;
        begin
          v_outcome := v_content::jsonb->>'outcome';
          v_first := v_content::jsonb->>'first_outcome';
        exception when others then
          v_outcome := null;
          v_first := null;
        end;
        if v_found = 0 then
          if v_row.last_attempt_at < now() - v_wait then
            update public.membership_snapshot_outbox set state = 'pending', outcome = 'no_answer'
             where event_id = v_row.event_id;
          end if;
          continue;
        end if;
        if v_code between 200 and 299 and v_outcome = 'duplicate'
           and public.federation_outcome_refused(v_first) then
          -- A retry of an event the receiver refused the first time: it
          -- stays refused, for the first reason, never delivered.
          update public.membership_snapshot_outbox
             set state = 'refused', outcome = v_first
           where event_id = v_row.event_id;
        elsif v_code between 200 and 299 then
          update public.membership_snapshot_outbox
             set state = 'delivered', delivered_at = now(), outcome = coalesce(v_outcome, 'delivered')
           where event_id = v_row.event_id;
        elsif v_code in (400, 409, 421, 422) then
          update public.membership_snapshot_outbox
             set state = 'refused', outcome = coalesce(v_outcome, 'http_' || v_code)
           where event_id = v_row.event_id;
        else
          update public.membership_snapshot_outbox
             set state = 'pending',
                 outcome = coalesce(v_outcome, case when coalesce(v_timed_out, false)
                                                    then 'timeout' else 'http_' || v_code end)
           where event_id = v_row.event_id;
        end if;
        v_settled := v_settled + 1;
      exception when others then
        if public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('membership_snapshot', v_row.event_id::text, sqlstate);
      end;
    end loop;
  end if;
  -- 2. what lapsed undelivered, and what can no longer matter
  update public.membership_snapshot_outbox set state = 'expired'
   where state in ('pending', 'sent') and valid_until <= now();
  delete from public.membership_snapshot_outbox
   where state in ('delivered', 'refused', 'expired') and valid_until <= now();
  -- 3. send
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    perform public.maintenance_run_keep('membership-snapshot-drain', v_started, v_settled, v_failures);
    return jsonb_build_object('settled', v_settled, 'sent', 0, 'transport', 'unavailable');
  end if;
  select * into v_home from public.membership_fact_home();
  for v_row in select * from public.membership_snapshot_outbox
                where state = 'pending' order by asserted_at, page limit 200 for update skip locked loop
    begin
      if v_row.target_installation_id is distinct from v_home.home_installation_id then
        update public.membership_snapshot_outbox set state = 'refused', outcome = 'home_changed'
         where event_id = v_row.event_id;
        continue;
      end if;
      begin
        v_headers := public.federation_envelope_headers('membership_fact',
          v_row.target_installation_id, v_row.event_id, '/federation-inbox', v_row.body);
      exception when sqlstate 'P0002' then
        update public.membership_snapshot_outbox set outcome = 'no_outbound_key'
         where event_id = v_row.event_id;
        continue;
      end;
      update public.membership_snapshot_outbox
         set state = 'sent', attempts = attempts + 1, last_attempt_at = now(),
             net_request_id = net.http_post(
               url := v_home.home_origin || '/functions/v1/federation-inbox',
               body := v_row.body,
               headers := v_headers || jsonb_build_object('Content-Type', 'application/json',
                                                          'apikey', v_home.home_key),
               timeout_milliseconds := 10000)
       where event_id = v_row.event_id;
      v_sent := v_sent + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('membership_snapshot', v_row.event_id::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('membership-snapshot-drain', v_started, v_settled + v_sent, v_failures);
  return jsonb_build_object('settled', v_settled, 'sent', v_sent);
end;
$function$;
revoke execute on function public.membership_snapshot_drain() from public, anon, authenticated;

-- ── 6. the files without an original ────────────────────────────────────────────────────────────────────────────────
alter table public.maintenance_state
  add column place_created_at timestamptz,
  add column place_name text,
  add column handed_created_at timestamptz,
  add column handed_name text,
  add constraint maintenance_state_place_whole check ((place_created_at is null) = (place_name is null)),
  add constraint maintenance_state_handed_whole check ((handed_created_at is null) = (handed_name is null));
comment on column public.maintenance_state.place_created_at is
  'With place_name: the last item the last finished run looked at, done or not. The next run goes on after it; empty, it begins with the oldest.';
comment on column public.maintenance_state.place_name is 'The name that goes with place_created_at: items of the same moment are told apart by it.';
comment on column public.maintenance_state.handed_created_at is
  'With handed_name: the last item given to the run that holds the lease. It becomes the place when that run finishes, and only then.';
comment on column public.maintenance_state.handed_name is 'The name that goes with handed_created_at.';
comment on table public.maintenance_state is
  'The lease of each installation-wide maintenance job, its last attempt, and the place where its next run goes on. Written by the service role only.';

-- restates 0799
create or replace function public.invoice_originals_sweep_claim_v1(p_lease_seconds integer)
 RETURNS TABLE(lease_token uuid, mode text, candidates jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_token uuid := gen_random_uuid();
  v_named text;
  v_candidates jsonb;
  v_place_at timestamptz;
  v_place_name text;
begin
  if p_lease_seconds is null or p_lease_seconds < 1 then
    raise exception 'a lease is required' using errcode = 'DKX13', detail = 'request';
  end if;
  insert into public.maintenance_state (job) values ('invoice-originals-sweep')
  on conflict do nothing;
  update public.maintenance_state
     set lease_token = v_token,
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_attempt_at = now()
   where job = 'invoice-originals-sweep'
     and (lease_until is null or lease_until < now())
  returning place_created_at, place_name into v_place_at, v_place_name;
  if not found then
    return;
  end if;
  -- Every stored path, from every listed column.
  select string_agg(format('select %I::text as p from public.%I where %I is not null',
                           c.column_name, c.table_name, c.column_name), ' union all ')
    into v_named
    from public.storage_path_columns() c;
  loop
    execute format($q$
    select coalesce(jsonb_agg(jsonb_build_object('name', o.name, 'created_at', o.created_at)
                              order by o.created_at, o.name), '[]'::jsonb)
      from (select o.name, o.created_at
              from storage.objects o
             where o.bucket_id = 'invoice-originals'
               and o.name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{64}\.pdf$'
               and o.created_at < now() - public.invoice_original_orphan_age()
               and ($1 is null or (o.created_at, o.name) > ($1, $2))
               and not exists (select 1 from (%s) n where n.p = o.name)
             order by o.created_at, o.name
             limit public.invoice_original_sweep_cap()) o
  $q$, v_named) into v_candidates using v_place_at, v_place_name;
    -- the last run ended exactly at the end: this one begins again with the oldest
    exit when v_place_at is null or v_candidates <> '[]'::jsonb;
    v_place_at := null;
    v_place_name := null;
  end loop;
  -- the last file handed out waits beside the lease until the run is finished; fewer files than a run takes: the end is
  -- reached, and the next run begins with the oldest
  if jsonb_array_length(v_candidates) = public.invoice_original_sweep_cap() then
    v_place_at := (v_candidates -> -1 ->> 'created_at')::timestamptz;
    v_place_name := v_candidates -> -1 ->> 'name';
  else
    v_place_at := null;
    v_place_name := null;
  end if;
  update public.maintenance_state
     set handed_created_at = v_place_at, handed_name = v_place_name
   where job = 'invoice-originals-sweep';
  return query
  select v_token,
         case when (public.setting_value(null, 'records.invoice_originals_sweep') #>> '{}') = 'remove'
              then 'remove' else 'report' end,
         v_candidates;
end;
$function$;
revoke execute on function public.invoice_originals_sweep_claim_v1(integer) from public, anon, authenticated;

-- restates 0799
create or replace function public.maintenance_finish_v1(p_job text, p_lease_token uuid, p_started_at timestamp with time zone, p_counts jsonb, p_failures jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state public.maintenance_state;
begin
  if p_counts is null or jsonb_typeof(p_counts) <> 'object'
     or jsonb_typeof(coalesce(p_failures, '[]'::jsonb)) <> 'array' then
    raise exception 'counts and failures are required' using errcode = 'DKX13', detail = 'request';
  end if;
  select * into v_state from public.maintenance_state where job = p_job for update;
  if not found or v_state.lease_token is distinct from p_lease_token then
    return false;
  end if;
  insert into public.maintenance_runs (job, started_at, counts, failures)
  values (p_job, coalesce(p_started_at, now()),
          (select coalesce(jsonb_object_agg(k, greatest(coalesce((v #>> '{}')::integer, 0), 0)), '{}'::jsonb)
             from jsonb_each(p_counts) as e(k, v)
            where jsonb_typeof(v) = 'number'),
          (select coalesce(jsonb_agg(jsonb_build_object('item', f ->> 'item', 'reason', f ->> 'reason')), '[]'::jsonb)
             from jsonb_array_elements(coalesce(p_failures, '[]'::jsonb)) f
            where f ->> 'reason' ~ '^[a-z_]+$'));
  -- the place moves to the last item this run was given, or back to the beginning, with the record and never without it
  update public.maintenance_state
     set lease_token = null, lease_until = null,
         place_created_at = handed_created_at, place_name = handed_name,
         handed_created_at = null, handed_name = null
   where job = p_job;
  return true;
end;
$function$;
revoke execute on function public.maintenance_finish_v1(text, uuid, timestamptz, jsonb, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1493);
