-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The jobs by the minute and the hour work for a business on a chosen date by its time. The run of the server leaves such a business
-- out, as if it were not there; it has a run of its own, which goes from one minute in which something falls due to the next. So a day
-- that is run through leaves the rows of a day that was lived through. A business in real time is worked for as before.

-- One function by its lines: each anchor stands there exactly once.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.patch(text, text[]) from public, anon;


-- ── 1. whom a run works for ──────────────────────────────────────────────────────────────────────────────────────────
create function public.business_job_for() returns uuid
language sql stable set search_path to 'public' as $function$ select nullif(current_setting('deskilo.job_business', true), '')::uuid $function$;
comment on function public.business_job_for() is 'The one business the jobs work for just now; null when they run for the server.';

create function public.business_job_now() returns timestamptz
language sql stable security definer set search_path to 'public' as $function$ select public.business_now(public.business_job_for()) $function$;
comment on function public.business_job_now() is 'The time by which a job looks for what is due: that of the one business it runs for, else the time of the server.';

create function public.business_job_serves(p_workspace_id uuid) returns boolean
language plpgsql stable security definer set search_path to 'public' as $function$
declare v_for text := coalesce(current_setting('deskilo.job_business', true), '');
begin
  if v_for <> '' then return p_workspace_id = v_for::uuid; end if;
  if coalesce(current_setting('deskilo.clock', true), '') = '-' then return true; end if; -- nobody has a chosen date
  return not exists (select 1 from public.workspace_clocks c where c.workspace_id = p_workspace_id and c.chosen_at is not null);
end
$function$;
comment on function public.business_job_serves(uuid) is 'Whether this run of a job works for a business: the run of the server leaves out who stands on a chosen date, a run for one business knows only that one.';
revoke execute on function public.business_job_for() from public, anon, authenticated;
revoke execute on function public.business_job_now() from public, anon, authenticated;
revoke execute on function public.business_job_serves(uuid) from public, anon, authenticated;

-- ── 2. the nine jobs ─────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.patch('session_attendance_close_tick', array[
  -- the setting is only asked for a class that is over
  [$a$where s.state = 'scheduled'$a$, $a$where s.state = 'scheduled' and s.ends_at < (select public.business_job_now())$a$],
  [$a$'sessions.attendance_close_minutes') < now()$a$, $a$'sessions.attendance_close_minutes') < public.business_job_now() and public.business_job_serves(s.workspace_id)$a$],
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('session_deposit_holds_tick', array[
  [$a$d.hold_until <= now()$a$, $a$d.hold_until <= public.business_job_now() and public.business_job_serves(d.workspace_id)$a$],
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('session_place_purchase_holds_tick', array[
  [$a$d.hold_until <= now()$a$, $a$d.hold_until <= public.business_job_now() and public.business_job_serves(d.workspace_id)$a$],
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('session_join_requests_lapse_tick', array[
  [$a$r.lapses_at <= now()$a$, $a$r.lapses_at <= public.business_job_now() and public.business_job_serves(r.workspace_id)$a$],
  [$a$decided_at = now()$a$, $a$decided_at = public.business_now(v_r.workspace_id)$a$],
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('session_offers_tick', array[
  [$a$b.offered_until <= now())$a$, $a$b.offered_until <= public.business_job_now()) and public.business_job_serves(s.workspace_id)$a$],
  [$a$b.offered_until <= now() for update$a$, $a$b.offered_until <= public.business_now(v_s.workspace_id) for update$a$],
  [$a$'cancelled', offered_until = null, cancelled_at = now()$a$, $a$'cancelled', offered_until = null, cancelled_at = public.business_now(v_s.workspace_id)$a$],
  [$a$cancelled_at = now()$a$, $a$cancelled_at = public.business_now(v_s.workspace_id)$a$],
  [$a$s.starts_at > now() order by$a$, $a$s.starts_at > public.business_job_now() and public.business_job_serves(s.workspace_id)
                and (v_one is null or s.service_id = any(v_watched) and s.starts_at <= v_until) order by$a$],
  -- A run for one business comes many times a day: it reads the rules of each service once, and looks at the classes that have come so near.
  [$a$  v_failures jsonb := '[]'::jsonb;
begin
$a$, $a$  v_failures jsonb := '[]'::jsonb;
  v_one uuid := public.business_job_for();
  v_watched uuid[];
  v_until timestamptz;
begin
  if v_one is not null then
    select array_agg(x.id), public.business_now(v_one) + make_interval(hours => max((x.rules ->> 'min_check_hours')::integer)) into v_watched, v_until
      from (select v.id, public.session_booking_rules(v_one, v.id) as rules from public.services v where v.workspace_id = v_one offset 0) x
     where (x.rules ->> 'min_participants')::integer > 0;
  end if;
$a$],
  [$a$or now() <$a$, $a$or public.business_now(v_s.workspace_id) <$a$],
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$]]);
select pg_temp.patch('session_generate_ahead', array[
  [$a$not public.business_at_rest(t.workspace_id)$a$, $a$not public.business_at_rest(t.workspace_id) and public.business_job_serves(t.workspace_id)$a$],
  [$a$else now() end$a$, $a$else public.business_now(e.workspace_id) end$a$]]);
select pg_temp.patch('session_room_hire_bill_tick', array[
  [$a$not public.business_at_rest(w.id)$a$, $a$not public.business_at_rest(w.id) and public.business_job_serves(w.id)$a$]]);
-- a count without lines is complete at the time of its own business
select pg_temp.patch('stock_cycle_counts_due', array[
  [$a$(p_workspace_id is null or pl.workspace_id = p_workspace_id)$a$, $a$case when p_workspace_id is null then public.business_job_serves(pl.workspace_id) else pl.workspace_id = p_workspace_id end$a$],
  [$a$completed_at = public.business_now(v_ws)$a$, $a$completed_at = public.business_now(p.workspace_id)$a$],
  [$a$where t.state = 'open' order by 1$a$, $a$where t.state = 'open' and public.business_job_serves(t.workspace_id) order by 1$a$]]);
-- What a provider answers and what is sent once more waits in real time: that stays with the run of the server, for every business.
select pg_temp.patch('session_notices_dispatch', array[
  [$a$v_started timestamptz := clock_timestamp();$a$, $a$v_started timestamptz := clock_timestamp(); -- real time: how long the job took$a$],
  [$a$v_answers := public.session_notice_answers();$a$, $a$v_answers := case when public.business_job_for() is null then public.session_notice_answers() else '{"answered": 0, "failures": []}'::jsonb end;$a$],
  [$a$where d.state = 'retry' and d.next_attempt_at <= now()$a$, $a$where d.state = 'retry' and d.next_attempt_at <= now() -- real time: the sending by a provider
                and public.business_job_for() is null$a$],
  [$a$set next_attempt_at = now() + make_interval(mins => 2 * greatest(v_d.attempts, 1))$a$, $a$set next_attempt_at = now() + make_interval(mins => 2 * greatest(v_d.attempts, 1)) -- real time: the sending by a provider$a$],
  -- a run for one business only looks at the classes its own reminder has come to
  [$a$  v_failures jsonb := '[]'::jsonb;
begin
$a$, $a$  v_failures jsonb := '[]'::jsonb;
  v_one uuid := public.business_job_for();
  v_tells boolean := v_one is null or public.feature_effective(v_one, 'sessionNotices');
  v_remind_until timestamptz := public.business_job_now() + make_interval(mins => (public.setting_value(v_one, 'sessions.reminder_lead_minutes') #>> '{}')::integer);
begin
$a$],
  [$a$and s.starts_at > now()$a$, $a$and s.starts_at > public.business_job_now()
       and (v_one is null or s.workspace_id = v_one and s.starts_at <= v_remind_until)$a$],
  [$a$l.lead) <= now()$a$, $a$l.lead) <= public.business_job_now()$a$],
  [$a$and public.feature_effective(b.workspace_id, 'sessionNotices') and not public.business_at_rest(b.workspace_id)$a$, $a$and case when v_one is null then public.feature_effective(b.workspace_id, 'sessionNotices') and not public.business_at_rest(b.workspace_id)
                and public.business_job_serves(b.workspace_id) else v_tells end$a$],
  [$a$q.due_at <= now() and coalesce(q.tried_at, q.due_at) <= now()$a$, $a$q.due_at <= public.business_job_now() and coalesce(q.tried_at, q.due_at) <= public.business_job_now()$a$],
  [$a$not public.business_at_rest(q.workspace_id)$a$, $a$not public.business_at_rest(q.workspace_id) and public.business_job_serves(q.workspace_id)$a$],
  [$a$v_reason, decided_at = now()$a$, $a$v_reason, decided_at = public.business_now(v_n.workspace_id)$a$],
  [$a$delivered_at = now(), decided_at = now()$a$, $a$delivered_at = public.business_now(v_n.workspace_id), decided_at = public.business_now(v_n.workspace_id)$a$],
  [$a$tried_at = now()$a$, $a$tried_at = public.business_now(v_n.workspace_id)$a$]]);
select pg_temp.patch('session_pass_endings_queue', array[
  [$a$not public.business_at_rest(w.id)$a$, $a$not public.business_at_rest(w.id) and public.business_job_serves(w.id)$a$]]);
-- The record of the runs tells the operator how the server does its work. What a run for one business left undone goes to who asked for it.
select pg_temp.patch('maintenance_run_keep', array[
  [$a$  -- two runs of one job at once keep$a$, $a$  if public.business_job_for() is not null then
    perform set_config('deskilo.job_failures', case when p_failures = '[]'::jsonb then '' else p_failures::text end, true);
    return;
  end if;
  -- two runs of one job at once keep$a$]]);

-- ── 3. the minutes of a business ─────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.workspace_clocks add column jobs_at timestamptz;
comment on column public.workspace_clocks.jobs_at is 'The minute of the business up to which its jobs by the minute and the hour have run.';
create function public.workspace_clocks_jobs_follow() returns trigger
language plpgsql set search_path to 'public' as $function$
begin
  -- forward they catch up from where they were, back they go on from there: nothing runs again
  new.jobs_at := case when new.stands_at is not null then least(new.jobs_at, new.stands_at) end;
  return new;
end
$function$;
comment on function public.workspace_clocks_jobs_follow() is 'A chosen date that is set, changed or given back: says from which minute the jobs of the business go on.';
create trigger workspace_clocks_jobs_follow before insert or update of set_at on public.workspace_clocks for each row execute function public.workspace_clocks_jobs_follow();
update public.workspace_clocks set jobs_at = stands_at where stands_at is not null;

create function public.business_minute_jobs() returns table (job text, place integer, every integer, minute integer)
language sql immutable set search_path to 'public' as $function$
  -- the notices come last, so that what the others say is told in the same minute
  select a.job, a.place::integer, case when m = '*' then 1 when m like '*/%' then substr(m, 3)::integer else 60 end, case when m ~ '^\d+$' then m::integer else 0 end
    from unnest(array['deskilo-sessions-ahead', 'deskilo-stock-cycle-counts', 'deskilo-session-room-hire', 'deskilo-session-attendance', 'deskilo-session-deposit-holds',
                      'deskilo-class-purchase-holds', 'deskilo-session-offers', 'deskilo-session-join-requests', 'deskilo-session-notices']) with ordinality a(job, place)
    join public.scheduled_jobs() s on s.job = a.job, split_part(s.schedule, ' ', 1) m
   order by 2
$function$;
comment on function public.business_minute_jobs() is 'The jobs of the minute and the hour that work by the time of the business, with the minutes the scheduler starts them at.';

create function public.business_minute_on(p_at timestamptz, p_every integer, p_minute integer) returns timestamptz
language sql immutable set search_path to 'public' as $function$
  select to_timestamp(ceil((extract(epoch from p_at) - 60 * p_minute) / (60 * p_every)) * 60 * p_every + 60 * p_minute)
$function$;
comment on function public.business_minute_on(timestamptz, integer, integer) is 'The first minute from a moment on at which a job of that rhythm starts.';

create function public.business_next_minute(p_workspace_id uuid, p_after timestamptz, p_until timestamptz) returns timestamptz
language sql stable security definer set search_path to 'public' as $function$
  -- What can fall due is read from the rows. An hour is looked back, because a job of the hour comes up to an hour after what it is for.
  with span as (select p_after - make_interval(hours => 1) as low, p_until as high),
  days as (select d::timestamp at time zone z as at from (select public.workspace_zone(p_workspace_id)) t(z), span,
             generate_series((low at time zone z)::date, (high at time zone z)::date, '1 day') d),
  rules as (select x.service_id, (r ->> 'min_participants')::integer as least_, make_interval(hours => (r ->> 'min_check_hours')::integer) as before
              from (select distinct s.service_id from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > low) x,
                   lateral (select public.session_booking_rules(p_workspace_id, x.service_id) offset 0) b(r)),
  due(job, at) as (
    select 'deskilo-session-attendance', s.ends_at + (select public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'))
      from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.ends_at <= high
    union all select 'deskilo-session-offers', b.offered_until from public.session_bookings b where b.workspace_id = p_workspace_id and b.state = 'offered'
    union all select 'deskilo-session-offers', s.starts_at - r.before from public.sessions s join rules r on r.service_id = s.service_id and r.least_ > 0
               where s.workspace_id = p_workspace_id and s.state = 'scheduled'
    union all select 'deskilo-session-deposit-holds', d.hold_until from public.session_deposits d where d.workspace_id = p_workspace_id and d.state = 'held'
    union all select 'deskilo-class-purchase-holds', d.hold_until from public.session_place_purchases d where d.workspace_id = p_workspace_id and d.state = 'held'
    union all select 'deskilo-session-join-requests', r.lapses_at from public.session_join_requests r where r.workspace_id = p_workspace_id and r.state = 'requested'
    union all select 'deskilo-session-notices', n.due_at from public.session_notices n where n.workspace_id = p_workspace_id and n.state = 'queued'
    union all select 'deskilo-session-notices', s.starts_at - (select make_interval(mins => (public.setting_value(p_workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::integer))
                from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > low
    union all select 'deskilo-session-room-hire', x.ends_at from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.state = 'reserved'
    -- with a new day: the timetable grows by one, a month of hire is over, a count falls due, a pass comes near its end
    union all select j.job, d.at from days d, public.business_minute_jobs() j where j.every = 60 or j.job = 'deskilo-session-notices')
  select min(m.at) from due d join public.business_minute_jobs() j on j.job = d.job, span, lateral (select public.business_minute_on(d.at, j.every, j.minute)) m(at)
   where d.at > low and d.at <= high and m.at > p_after and m.at <= p_until
$function$;
comment on function public.business_next_minute(uuid, timestamptz, timestamptz) is 'The next minute in which a job by the minute or the hour finds something due in a business; null when nothing falls due until then.';

create function public.business_minute_job(p_job text) returns integer
language plpgsql security definer set search_path to 'public' as $function$
begin
  return case p_job
    when 'deskilo-sessions-ahead' then public.session_generate_ahead()
    when 'deskilo-stock-cycle-counts' then public.stock_cycle_counts_due()
    when 'deskilo-session-room-hire' then public.session_room_hire_bill_tick()
    when 'deskilo-session-attendance' then public.session_attendance_close_tick()
    when 'deskilo-session-deposit-holds' then (public.session_deposit_holds_tick() ->> 'holds_lapsed')::integer
    when 'deskilo-class-purchase-holds' then (public.session_place_purchase_holds_tick() ->> 'holds_lapsed')::integer
    when 'deskilo-session-offers' then (select sum(e.value::integer) from jsonb_each_text(public.session_offers_tick()) e)
    when 'deskilo-session-join-requests' then public.session_join_requests_lapse_tick()
    when 'deskilo-session-notices' then (select sum(e.value::integer) from jsonb_each_text(public.session_notices_dispatch()) e)
  end;
end
$function$;
comment on function public.business_minute_job(text) is 'Runs one job by the minute or the hour and says how much it did.';

create function public.business_minute_run(p_workspace_id uuid, p_minute timestamptz, p_at timestamptz, p_stops boolean) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  j record;
  v_at timestamptz;
  v_n integer;
  v_left record;
  v_made jsonb := '{}';
  v_code text;
  v_message text;
begin
  for j in select o.* from public.business_minute_jobs() o where public.business_minute_on(p_minute, o.every, o.minute) = p_minute order by o.place loop
    v_at := p_at + j.place * make_interval(secs => 0.001);
    begin
      perform public.business_clock_remember(p_workspace_id, v_at);
      perform set_config('deskilo.job_business', p_workspace_id::text, true), set_config('deskilo.job_failures', '', true);
      v_n := public.business_minute_job(j.job);
      if p_stops then
        -- The run of the server writes a failure down and goes on. Here there is one business, and its day has to stop.
        select f.e ->> 'item' as item, f.e ->> 'reason' as reason into v_left
          from jsonb_array_elements(coalesce(nullif(current_setting('deskilo.job_failures', true), ''), '[]')::jsonb) f(e) limit 1;
        if v_left.item is null and j.job = 'deskilo-session-room-hire' then
          select r.kind as item, r.code as reason into v_left from public.billing_refusals r
           where r.workspace_id = p_workspace_id and r.member_id is null and r.kind = 'room_hire' order by r.last_at desc limit 1;
        end if;
        if v_left.item is not null then raise exception 'the job stopped: % %', v_left.item, v_left.reason using errcode = 'DKT06'; end if;
      end if;
      if v_n > 0 then v_made := v_made || jsonb_build_object(j.job, v_n); end if;
    exception when others then
      if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text;
      if p_stops then
        perform public.refuse('DKT06', jsonb_build_object('reason', 'minute_job', 'job', j.job, 'place', j.place, 'at', v_at, 'code', v_code), v_message);
      end if;
      raise log 'the job % of the business % is left to the next minute (%)', j.job, p_workspace_id, v_code;
    end;
  end loop;
  perform set_config('deskilo.job_business', '', true), set_config('deskilo.job_failures', '', true);
  return v_made;
end
$function$;
comment on function public.business_minute_run(uuid, timestamptz, timestamptz, boolean) is 'One minute of a business: the jobs that start at that minute, dated at a moment of the business. On a day that is run through, a job that leaves something undone stops it and is named.';

create function public.business_minutes_run(p_workspace_id uuid, p_from timestamptz, p_until timestamptz, p_stops boolean, p_made jsonb default '{}') returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_at timestamptz := date_trunc('minute', p_from);
  -- what people did last may be due at once: the first minute always runs, and the one after a minute in which something was done
  v_again boolean := true;
  v_now jsonb;
begin
  loop
    v_at := case when v_again then v_at + make_interval(mins => 1) else public.business_next_minute(p_workspace_id, v_at, p_until) end;
    exit when v_at is null or v_at > p_until;
    v_now := public.business_minute_run(p_workspace_id, v_at, v_at, p_stops);
    -- The timetable counts each entry it looked at, also when nothing was new. A notice that is told makes nothing else due, but a run
    -- of them ends at two hundred.
    v_again := v_now - 'deskilo-sessions-ahead' - 'deskilo-session-notices' <> '{}'::jsonb or (v_now ->> 'deskilo-session-notices')::integer >= 200;
    select p_made || coalesce(jsonb_object_agg(e.key, e.value::integer + coalesce((p_made ->> e.key)::integer, 0)), '{}') into p_made from jsonb_each_text(v_now) e;
  end loop;
  return p_made;
end
$function$;
comment on function public.business_minutes_run(uuid, timestamptz, timestamptz, boolean, jsonb) is 'Goes through the minutes of a business after one moment up to another, from one in which something falls due to the next, and adds up what each job did.';

create function public.business_minutes_tick() returns integer
language plpgsql security definer set search_path to 'public' as $function$
declare
  v record;
  c public.workspace_clocks;
  v_until timestamptz;
  v_real timestamptz := date_trunc('minute', clock_timestamp()); -- real time: a clock that stands still is worked for as often as any other
  v_n integer := 0;
begin
  for v in select w.workspace_id from public.workspace_clocks w where w.chosen_at is not null and w.arrived and not public.business_at_rest(w.workspace_id) order by w.workspace_id loop
    begin
      perform public.workspace_clock_hold(v.workspace_id);
      select * into c from public.workspace_clocks w where w.workspace_id = v.workspace_id for update;
      -- on the way to a later day the days are run first, each with its minutes
      continue when c.chosen_at is null or not c.arrived;
      v_until := public.business_now(v.workspace_id);
      perform public.business_minutes_run(v.workspace_id, coalesce(c.jobs_at, c.stands_at), v_until, false);
      if not c.runs then perform public.business_minute_run(v.workspace_id, v_real, v_until, false); end if;
      if c.jobs_at is distinct from date_trunc('minute', v_until) then
        update public.workspace_clocks w set jobs_at = date_trunc('minute', v_until) where w.workspace_id = v.workspace_id;
      end if;
      v_n := v_n + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      raise log 'the minutes of the business % are left to the next run (%)', v.workspace_id, sqlstate;
    end;
    perform set_config('deskilo.clock', '', true);
  end loop;
  return v_n;
end
$function$;
comment on function public.business_minutes_tick() is 'Every minute: the jobs by the minute and the hour for each business that stands on a chosen date, by its time.';
revoke execute on function public.workspace_clocks_jobs_follow() from public, anon, authenticated;
revoke execute on function public.business_minute_jobs() from public, anon, authenticated;
revoke execute on function public.business_minute_on(timestamptz, integer, integer) from public, anon, authenticated;
revoke execute on function public.business_next_minute(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.business_minute_job(text) from public, anon, authenticated;
revoke execute on function public.business_minute_run(uuid, timestamptz, timestamptz, boolean) from public, anon, authenticated;
revoke execute on function public.business_minutes_run(uuid, timestamptz, timestamptz, boolean, jsonb) from public, anon, authenticated;
revoke execute on function public.business_minutes_tick() from public, anon, authenticated;

-- ── 4. what the comparison found ───────────────────────────────────────────────────────────────────────────────────
-- A decision learns its business from its event, in a trigger: the moment is asked for after that, before it nobody's clock is found.
drop trigger a0_business_time on public.event_decisions;
create trigger event_decisions_moment before insert on public.event_decisions for each row execute function public.business_time_stamp('decided_at');

-- ── 5. the day and the minute of the scheduler ───────────────────────────────────────────────────────────────────────
select pg_temp.patch('workspace_clock_days_tick', array[
  [$a$  return v_n;$a$, $a$  perform public.business_minutes_tick();
  return v_n;$a$]]);
-- A day takes the minutes since the last one along, in the order of the clock: up to each job of the day, and then up to where it ends.
select pg_temp.patch('workspace_day_run', array[
  [$a$  v_tries jsonb;$a$, $a$  v_tries jsonb;
  v_minutes jsonb := '{}';
  v_from timestamptz;
  v_detail text;$a$],
  [$a$  v_day := (c.stands_at at time zone v_zone)::date + 1;$a$, $a$  v_day := (c.stands_at at time zone v_zone)::date + 1;
  v_from := coalesce(c.jobs_at, c.stands_at);$a$],
  [$a$arrived = v_arrived where$a$, $a$arrived = v_arrived, jobs_at = date_trunc('minute', v_stands) where$a$],
  [$a$      v_at := least(coalesce(v_at, v_stands), v_stands) + v_job.place * make_interval(secs => 0.001);$a$, $a$      v_at := least(coalesce(v_at, v_stands), v_stands);
      v_minutes := public.business_minutes_run(p_workspace_id, v_from, v_at, true, v_minutes);
      v_from := greatest(v_from, v_at);
      v_at := v_at + v_job.place * make_interval(secs => 0.001);$a$],
  [$a$      v_ran := v_ran || v_row;
    end loop;$a$, $a$      v_ran := v_ran || v_row;
    end loop;
    v_minutes := public.business_minutes_run(p_workspace_id, v_from, v_stands, true, v_minutes);
    -- a job by the minute or the hour has one line for the day, when it had something to do
    for v_job in select o.job, o.place, (v_minutes ->> o.job)::integer as made from public.business_minute_jobs() o where v_minutes ? o.job order by o.place loop
      v_row := null;
      v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_job.job; v_row.place := 10 + v_job.place; v_row.made := v_job.made;
      v_row.business_at := v_stands; v_row.started_at := v_moved; v_row.outcome := 'done';
      v_row.finished_at := clock_timestamp(); -- real time: when the run was through with it
      v_ran := v_ran || v_row;
    end loop;$a$],
  [$a$v_message = message_text;$a$, $a$v_message = message_text, v_detail = pg_exception_detail;
    if v_code = 'DKT06' and v_detail like '{%' and v_detail::jsonb ? 'job' then
      v_row := null; v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_detail::jsonb ->> 'job'; v_row.place := 10 + (v_detail::jsonb ->> 'place')::integer;
      v_row.business_at := (v_detail::jsonb ->> 'at')::timestamptz; v_row.started_at := v_moved; v_code := v_detail::jsonb ->> 'code';
    end if;$a$]]);

select public.set_deskilo_schema_version(1540);
