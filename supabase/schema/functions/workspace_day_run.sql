-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_day_run(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.workspace_clocks;
  v_zone text := public.workspace_zone(p_workspace_id);
  v_claims text := coalesce(current_setting('request.jwt.claims', true), '');
  v_sub text := coalesce(current_setting('request.jwt.claim.sub', true), '');
  v_day date;
  v_stands timestamptz;
  v_moved timestamptz := clock_timestamp();
  v_arrived boolean := true;
  v_job record;
  v_at timestamptz;
  v_started timestamptz;
  v_made integer;
  v_ran public.workspace_clock_days[] := '{}';
  v_row public.workspace_clock_days;
  v_code text;
  v_message text;
  v_tries jsonb;
  v_minutes jsonb := '{}';
  v_from timestamptz;
  v_detail text;
  v_why text;
begin
  perform public.workspace_clock_hold(p_workspace_id);
  select * into c from public.workspace_clocks w where w.workspace_id = p_workspace_id for update;
  if c.chosen_at is null or public.workspace_clock_days_open(c) = 0 then return; end if;
  v_day := (c.stands_at at time zone v_zone)::date + 1;
  v_from := coalesce(c.jobs_at, c.stands_at);
  if c.arrived then
    -- It runs on and passed midnight: the new day begins at its midnight, reached at the real moment that belongs to it.
    v_stands := v_day::timestamp at time zone v_zone;
    v_moved := c.moved_at + (v_stands - c.stands_at);
  elsif v_day = (c.chosen_at at time zone v_zone)::date then
    v_stands := c.chosen_at;
  else
    v_stands := (v_day + (c.chosen_at at time zone v_zone)::time) at time zone v_zone;
    v_arrived := false;
  end if;
  begin
    update public.workspace_clocks w set stands_at = v_stands, moved_at = v_moved, arrived = v_arrived, jobs_at = date_trunc('minute', v_stands) where w.workspace_id = p_workspace_id;
    -- As at night: the jobs run for nobody. Who pressed the button is not the one who issues.
    perform set_config('request.jwt.claims', '', true), set_config('request.jwt.claim.sub', '', true);
    for v_job in
      select j.* from public.workspace_day_jobs() j
       where not exists (select 1 from public.workspace_clock_days d
                          where d.workspace_id = p_workspace_id and d.day = v_day and d.job = j.job and d.outcome = 'done' and d.counts)
       order by j.place
    loop
      -- The moment this job has on that day of the business; nothing is dated after the moment the business then stands on.
      select x.at into v_at from (select ((v_day + n) + v_job.at_utc) at time zone 'UTC' as at from generate_series(-1, 1) n) x
       where (x.at at time zone v_zone)::date = v_day order by x.at limit 1;
      v_at := least(coalesce(v_at, v_stands), v_stands);
      v_minutes := public.business_minutes_run(p_workspace_id, v_from, v_at, true, v_minutes);
      v_from := greatest(v_from, v_at);
      v_at := v_at + v_job.place * make_interval(secs => 0.001);
      perform public.business_clock_remember(p_workspace_id, v_at);
      v_started := clock_timestamp();
      v_row := null;
      v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_job.job; v_row.place := v_job.place;
      v_row.business_at := v_at; v_row.started_at := v_started;
      v_made := public.workspace_day_job(p_workspace_id, v_job.job);
      v_row.made := v_made; v_row.outcome := 'done'; v_row.finished_at := clock_timestamp();
      v_ran := v_ran || v_row;
    end loop;
    v_minutes := public.business_minutes_run(p_workspace_id, v_from, v_stands, true, v_minutes);
    -- a job by the minute or the hour has one line for the day, when it had something to do
    for v_job in select o.job, o.place, (v_minutes ->> o.job)::integer as made from public.business_minute_jobs() o where v_minutes ? o.job order by o.place loop
      v_row := null;
      v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_job.job; v_row.place := 10 + v_job.place; v_row.made := v_job.made;
      v_row.business_at := v_stands; v_row.started_at := v_moved; v_row.outcome := 'done';
      v_row.finished_at := clock_timestamp(); -- real time: when the run was through with it
      v_ran := v_ran || v_row;
    end loop;
  exception when others then
    -- Another run was met, or the server ends: nothing is said about the day, the next call makes it.
    if public.billing_run_collided(sqlstate) or public.maintenance_run_ends(sqlstate) then raise; end if;
    get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
    if v_code = 'DKT06' and v_detail like '{%' then
      v_why := v_detail::jsonb ->> 'own';
    end if;
    if v_code = 'DKT06' and v_detail like '{%' and v_detail::jsonb ? 'job' then
      v_row := null; v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := v_detail::jsonb ->> 'job'; v_row.place := 10 + (v_detail::jsonb ->> 'place')::integer;
      v_row.business_at := (v_detail::jsonb ->> 'at')::timestamptz; v_row.started_at := v_moved; v_code := v_detail::jsonb ->> 'code';
    end if;
    for i in 1 .. cardinality(v_ran) loop v_ran[i].outcome := 'taken_back'; end loop;
    if v_row.job is null then v_row.workspace_id := p_workspace_id; v_row.day := v_day; v_row.job := 'day'; v_row.place := 0;
      v_row.business_at := v_stands; v_row.started_at := v_moved; end if;
    v_row.outcome := 'failed'; v_row.made := null; v_row.finished_at := clock_timestamp(); v_row.code := v_code; v_row.reason := v_why; v_row.message := left(v_message, 300);
    v_ran := v_ran || v_row;
  end;
  perform set_config('request.jwt.claims', v_claims, true), set_config('request.jwt.claim.sub', v_sub, true);
  -- Each run is a line of its own: the one before it stays as the record and no longer counts.
  select coalesce(jsonb_object_agg(d.job, d.tries), '{}') into v_tries from public.workspace_clock_days d where d.workspace_id = p_workspace_id and d.day = v_day and d.counts;
  update public.workspace_clock_days d set counts = false
   where d.workspace_id = p_workspace_id and d.day = v_day and d.counts and (d.job = 'day' or d.job in (select r.job from unnest(v_ran) r));
  insert into public.workspace_clock_days (workspace_id, day, job, place, business_at, started_at, finished_at, outcome, made, code, reason, message, tries)
  select r.workspace_id, r.day, r.job, r.place, r.business_at, r.started_at, r.finished_at, r.outcome, r.made, r.code, r.reason, r.message,
         1 + coalesce((v_tries ->> r.job)::integer, 0) from unnest(v_ran) r;
  perform set_config('deskilo.clock', '', true);
end
$function$
