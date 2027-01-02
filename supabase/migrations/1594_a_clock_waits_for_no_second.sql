-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The run of every minute for the businesses with a chosen date held the clock of one business while it waited for the
-- clock of the next. A reader of both, such as the run that sends the notices of the sessions or a page that asks in two
-- businesses, holds the second and waits for the first: neither goes on, and the server ends one of them. Mostly that was
-- the run of the notices, which then sent nothing for any business, minute after minute (#5759).
--
-- Now the run waits only as long as it holds no clock itself, so for its first business. Every further one it takes when it
-- is free, and leaves it to the next run otherwise. Which one is the first changes, so that none is left out for long.

-- Holds the clock of the business for the run of every minute, and says whether it has it.
create function public.workspace_clock_hold_next(p_workspace_id uuid) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('deskilo.clock_held', true), '') = '' then
    perform public.workspace_clock_hold(p_workspace_id); -- nothing is held yet, so nobody can wait for this one
  elsif not pg_try_advisory_xact_lock(hashtext(p_workspace_id::text))
     or not pg_try_advisory_xact_lock(public.business_clock_key(p_workspace_id)) then
    return false;
  end if;
  perform set_config('deskilo.clock', '', true), set_config('deskilo.clock_held', 'yes', true);
  return true;
end
$$;
comment on function public.workspace_clock_hold_next(uuid) is 'Holds the clock of a business for the run of every minute: it waits for the first one of a transaction, and takes each further one only when it is free (#5759).';
revoke execute on function public.workspace_clock_hold_next(uuid) from public, anon, authenticated;

create or replace function public.workspace_clock_days_tick() returns integer
language plpgsql security definer set search_path = public as $$
declare
  v record;
  v_n integer := 0;
begin
  for v in
    select c.workspace_id from public.workspace_clocks c
     where c.chosen_at is not null and c.runs and c.arrived and public.workspace_clock_days_open(c) > 0
       and not public.business_at_rest(c.workspace_id)
       -- a day that stopped waits for somebody to look at it, and is not tried every minute
       and not exists (select 1 from public.workspace_clock_days d
                        where d.workspace_id = c.workspace_id and d.outcome = 'failed' and d.counts
                          and d.day = (c.stands_at at time zone public.workspace_zone(c.workspace_id))::date + 1)
     order by c.moved_at, c.workspace_id -- who waited longest comes first, and the first is the one a run waits for
  loop
    begin
      continue when not public.workspace_clock_hold_next(v.workspace_id); -- the next run has its day
      perform public.workspace_day_run(v.workspace_id);
      v_n := v_n + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      raise log 'the day of the business % is left to the next run (%)', v.workspace_id, sqlstate;
    end;
  end loop;
  perform public.business_minutes_tick();
  return v_n;
end
$$;
revoke execute on function public.workspace_clock_days_tick() from public, anon, authenticated;

create or replace function public.business_minutes_tick() returns integer
language plpgsql security definer set search_path = public as $$
declare
  v record;
  c public.workspace_clocks;
  v_until timestamptz;
  v_real timestamptz := date_trunc('minute', clock_timestamp()); -- real time: a clock that stands still is worked for as often as any other
  v_n integer := 0;
begin
  for v in select w.workspace_id from public.workspace_clocks w where w.chosen_at is not null and w.arrived and not public.business_at_rest(w.workspace_id) 
            order by md5(w.workspace_id::text || v_real) loop -- another order each minute: a run waits for its first one, so none is left out time after time
    begin
      continue when not public.workspace_clock_hold_next(v.workspace_id); -- the next run makes up its minutes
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
$$;
revoke execute on function public.business_minutes_tick() from public, anon, authenticated;

select public.set_deskilo_schema_version(1594);
