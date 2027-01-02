-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_enter_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_now timestamptz := now(); -- real time: visits are counted by the day of the server
  v_today date := (v_now at time zone 'UTC')::date;
  v_each integer := (public.setting_value(null, 'instance.look_visits_per_visitor') #>> '{}')::integer;
  v_all integer := (public.setting_value(null, 'instance.look_visits_per_day') #>> '{}')::integer;
  v_minutes integer := (public.setting_value(null, 'instance.look_visit_minutes') #>> '{}')::integer;
  v_day public.look_days;
  v_caller text;
  v_mine integer;
  v_id uuid;
begin
  if auth.uid() is not null or not public.look_call() then
    perform public.refuse('DKN01', null, 'only a visitor without an account begins a visit');
  end if;
  -- one after the other: the row of the day is held until the end
  insert into public.look_days as d (day) values (v_today) on conflict (day) do update set visits = d.visits returning * into v_day;
  update public.look_days set salt = null where day < v_today and salt is not null;
  delete from public.look_visits where day < v_today and ends_at < v_now;
  v_caller := md5(v_day.salt::text || '|' || public.look_caller());
  select count(*) into v_mine from public.look_visits v where v.day = v_today and v.caller = v_caller;
  if v_day.visits >= v_all or v_mine >= v_each then
    perform public.refuse('DKR38', jsonb_build_object('reason', case when v_mine >= v_each then 'visits_used' else 'day_full' end),
                          'no more visits today: come back tomorrow');
  end if;
  insert into public.look_visits (day, caller, ends_at) values (v_today, v_caller, v_now + make_interval(mins => v_minutes)) returning id into v_id;
  update public.look_days set visits = visits + 1, visitors = visitors + case when v_mine = 0 then 1 else 0 end where day = v_today;
  return jsonb_build_object('visit', v_id, 'ends_at', v_now + make_interval(mins => v_minutes));
end
$function$
