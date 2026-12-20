-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (create_series patched at four asserted anchors; its parameters, rights, refusals and answer are unchanged; no row
-- changes)
--
-- #5310 (split from #5119 box 3) -- a reservation series keeps its wall time across a clock change. The specification
-- (section 11) says a recurring series recurs in workspace-local time. create_series stepped from one occurrence to the
-- next by adding seven days (or one) to the instant. Postgres adds days to a timestamptz in the SESSION's time zone,
-- which is UTC for the app, so a 09:00-12:00 weekly series in Europe/Paris booked 10:00-13:00 after the spring change
-- and 08:00-11:00 after the autumn one; in America/New_York the same, on other weeks. preview_series and
-- convert_to_series book through create_series and moved with it.
--
-- Each occurrence is now the first one's local start and end times on its own local day, turned into instants by
-- session_wall_instant with the policy the timetable uses by default ('earlier'): a time the clock skips (02:30 on the
-- spring change) reads with the offset from before the change (03:30 on the clock), a time it repeats (02:30 on the
-- autumn change) is the first of the two. No second policy. A date whose resolved end is not after its resolved start
-- (a window that starts in the skipped hour and ends at its edge) is reported as skipped, never booked shifted. The
-- weekday filter reads the occurrence's local day. The first occurrence is still exactly the instants the caller sent.
--
-- Effect on apps: an app of the last release calls create_series, preview_series and convert_to_series as before and
-- reads the same three keys; its occurrences keep their wall time where they used to move by an hour.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.create_series(uuid, uuid, timestamp with time zone, timestamp with time zone, text, timestamp with time zone, uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
  v_step interval;
  v_dow int;
$o$,
    $n$
  v_step interval;
  v_dow int;
  -- #5310: the first occurrence's local start and end, the occurrence's number and local day
  v_first_local timestamp;
  v_end_local timestamp;
  v_k int := 0;
  v_day date;
$n$);
  if v_def is null then
    raise exception '#5310: anchor 1 of create_series is not where expected' using errcode = 'P0001';
  end if;

  v_def := pg_temp.anchor_replace(v_def, $o$
  v_step := case when p_pattern = 'weekly' then make_interval(days => 7) else make_interval(days => 1) end;
$o$,
    $n$
  v_step := case when p_pattern = 'weekly' then make_interval(days => 7) else make_interval(days => 1) end;
  -- #5310: every occurrence keeps the first one's wall times in the workspace's zone (spec section 11)
  v_first_local := p_first_start at time zone v_tz;
  v_end_local := p_first_end at time zone v_tz;
  v_day := v_first_local::date;
$n$);
  if v_def is null then
    raise exception '#5310: anchor 2 of create_series is not where expected' using errcode = 'P0001';
  end if;

  v_def := pg_temp.anchor_replace(v_def, $o$
    v_dow := extract(isodow from v_start at time zone v_tz)::int;
    if p_pattern <> 'weekdays' or v_dow between 1 and 5 then
      begin
$o$,
    $n$
    v_dow := extract(isodow from v_day)::int;
    if (p_pattern <> 'weekdays' or v_dow between 1 and 5) and v_end <= v_start then
      -- #5310: the clock change leaves this date no time between its wall start and end: skipped, never shifted
      v_skipped := v_skipped || to_jsonb(v_start);
    elsif p_pattern <> 'weekdays' or v_dow between 1 and 5 then
      begin
$n$);
  if v_def is null then
    raise exception '#5310: anchor 3 of create_series is not where expected' using errcode = 'P0001';
  end if;

  v_def := pg_temp.anchor_replace(v_def, $o$
    v_start := v_start + v_step;
    v_end := v_end + v_step;
$o$,
    $n$
    -- #5310: the next occurrence is the first one's wall times on its own local day, resolved by session_wall_instant
    -- with the timetable's default policy: a skipped time reads with the offset before the change, a repeated time is
    -- the first one. Adding days to the instant would add them in the session's zone and move the wall time.
    v_k := v_k + 1;
    v_day := (v_first_local + v_step * v_k)::date;
    select w.instant into v_start
      from public.session_wall_instant(v_day, (v_first_local + v_step * v_k)::time, v_tz, 'earlier') w;
    select w.instant into v_end
      from public.session_wall_instant((v_end_local + v_step * v_k)::date, (v_end_local + v_step * v_k)::time, v_tz,
                                       'earlier') w;
$n$);
  if v_def is null then
    raise exception '#5310: anchor 4 of create_series is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1231);
