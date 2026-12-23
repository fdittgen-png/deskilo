-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_series_windows(p_workspace_id uuid, p_kind text, p_starts_at timestamp with time zone, p_unit text, p_units integer, p_ends_at timestamp with time zone, p_pattern text, p_until date)
 RETURNS TABLE(on_day date, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_end timestamptz := public.space_rental_end(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at);
  v_tz text := (select w.timezone from public.workspaces w where w.id = p_workspace_id);
  v_first timestamp := p_starts_at at time zone v_tz;
  v_last timestamp := v_end at time zone v_tz;
  v_step interval;
  v_k int := 0;
  v_before timestamptz;
begin
  v_step := case p_pattern when 'weekly' then make_interval(days => 7) when 'monthly' then make_interval(months => 1) end;
  if v_step is null then
    raise exception 'a rental repeats weekly or monthly' using errcode = 'DKK41';
  end if;
  if p_until is null or p_until < v_first::date then
    raise exception 'the last day of a series is not before its first' using errcode = 'DKK41',
      detail = jsonb_build_object('reason', 'series_until_before_start')::text;
  end if;
  loop
    on_day := (v_first + v_step * v_k)::date;
    exit when on_day > p_until;
    if v_k >= public.space_rental_series_max_dates() then
      raise exception 'a series holds at most % dates', public.space_rental_series_max_dates() using errcode = 'DKK34',
        detail = jsonb_build_object('dates', public.space_rental_series_max_dates())::text;
    end if;
    if v_k = 0 then
      starts_at := p_starts_at;
      ends_at := v_end;
    else
      starts_at := (select w.instant from public.session_wall_instant(on_day, v_first::time, v_tz, 'earlier') w);
      -- a length is counted anew from each date; an end keeps its wall time and its distance in days
      ends_at := case when p_unit is not null and p_units is not null
        then public.price_unit_span_end(p_unit, starts_at, p_units, p_workspace_id)
        else (select w.instant from public.session_wall_instant(on_day + (v_last::date - v_first::date), v_last::time, v_tz,
                                                                'earlier') w) end;
    end if;
    -- a clock change can leave a date no time at all
    if ends_at is null or ends_at <= starts_at then
      raise exception 'one place, and an end after the start' using errcode = 'DKK41',
        detail = jsonb_build_object('series_date', on_day)::text;
    end if;
    -- a rental longer than the step would take its own next date
    if v_before > starts_at then
      raise exception 'a rental of a series ends before the next one starts' using errcode = 'DKK41',
        detail = jsonb_build_object('reason', 'series_dates_overlap', 'series_date', on_day)::text;
    end if;
    v_before := ends_at;
    return next;
    v_k := v_k + 1;
  end loop;
end $function$
