-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.submit_trace_timings_v1(p_space_id uuid, p_meta jsonb, p_rows jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_per_hour integer := (public.setting_value(null, 'trace.timings_per_hour') #>> '{}')::integer;
  v_min_ms integer := (public.setting_value(null, 'trace.timing_min_ms') #>> '{}')::integer;
  v_keep_days integer := (public.setting_value(null, 'trace.timings_retention_days') #>> '{}')::integer;
  v_batch_max integer := (public.setting_value(null, 'trace.timings_batch_max') #>> '{}')::integer;
  v_device text := p_meta ->> 'device_id';
  v_launch text := p_meta ->> 'launch_id';
  v_recent integer;
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'sign in to send timings');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'an assistant''s session sends no timings');
  end if;
  if p_space_id is null or not public.is_member_of(p_space_id) then
    return 'not_member';
  end if;
  if not public.feature_effective(p_space_id, 'performanceTraces') or v_per_hour = 0 then
    return 'off';
  end if;
  if v_device is null or v_device !~ '^[A-Za-z0-9_-]{8,64}$' or v_launch is null or v_launch !~ '^[A-Za-z0-9_-]{8,64}$'
     -- a version and a platform are words of a strict shape, never free text: nothing personal can ride in them
     or coalesce(p_meta ->> 'app_version', '') !~ '^[0-9A-Za-z.+_-]{1,40}$'
     or coalesce(p_meta ->> 'platform', '') !~ '^[a-z][a-z0-9_]{0,39}$'
     or jsonb_typeof(p_rows) is distinct from 'array' then
    return 'malformed';
  end if;
  if jsonb_array_length(p_rows) > v_batch_max then
    return 'too_large';
  end if;
  -- one person's spans are counted one sending at a time: two at once never both slip under the budget
  perform pg_advisory_xact_lock(hashtextextended('trace_timings:' || auth.uid()::text, 0));
  select count(*) into v_recent from public.trace_timings
   where created_by_user = auth.uid() and reported_at > now() - make_interval(hours => 1);
  if v_recent >= v_per_hour then
    return 'rate_limited';
  end if;
  delete from public.trace_timings where reported_at < now() - make_interval(days => v_keep_days);
  insert into public.trace_timings
    (space_id, device_id, launch_id, app_version, schema_version, platform, route, kind, label, started_ms, duration_ms)
  select p_space_id, v_device, v_launch, p_meta ->> 'app_version',
         case when (p_meta ->> 'schema_version') ~ '^[0-9]{1,9}$' then (p_meta ->> 'schema_version')::integer end,
         p_meta ->> 'platform', x.route, x.kind, x.label, x.started_ms, x.duration_ms
    from (select public.trace_clean(r ->> 'route', 120) as route, r ->> 'kind' as kind,
                 public.trace_clean(r ->> 'label', 80) as label,
                 case when (r ->> 'started_ms') ~ '^[0-9]{1,7}$' then (r ->> 'started_ms')::integer end as started_ms,
                 case when (r ->> 'duration_ms') ~ '^[0-9]{1,7}$' then (r ->> 'duration_ms')::integer end as duration_ms
            from jsonb_array_elements(p_rows) r
           where jsonb_typeof(r) = 'object') x
   where x.route <> '' and x.kind in ('screen', 'provider', 'rpc', 'task', 'frame')
     and x.started_ms between 0 and 3600000 and x.duration_ms between 0 and 3600000
     and (x.kind = 'screen' or x.duration_ms >= v_min_ms)
   limit v_per_hour - v_recent;
  return 'stored';
end;
$function$
