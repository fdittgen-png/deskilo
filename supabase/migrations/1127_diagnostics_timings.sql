-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature, four platform settings, one table nobody reads, one way in and one way out for the operator)
--
-- #4731 T1 -- where the time goes: the apps may send how long a form took to show and what it waited for, so the
-- installation's operator can see, per form, where the time was spent and which tasks run long. Beside the error reports
-- of 0956, under the same rules.
--   public.trace_timings          insert-only: one measured span per row -- the form's route (a pattern, never an id),
--                                 what was measured (screen, provider, rpc, task, frame) and its name, when it started
--                                 from the form's opening and how long it took; the device, the app launch, the versions
--                                 and the platform. No member reads it: it has no `workspace_id` and no select grant.
--   trace_clean(text, int)        the server's own redaction: a route or a name loses its query, every e-mail, every
--                                 uuid and every run of three digits or more, and any other character. The app redacts
--                                 first; what arrives is redacted again, whatever sent it.
--   submit_trace_timings_v1       the one way in. A signed-in member of the business, never an assistant's session
--                                 (DKN01), with `performanceTraces` on there (the app adds the person's Privacy switch).
--                                 What is not stored is an answer: 'not_member', 'off', 'malformed', 'too_large',
--                                 'rate_limited'. A span shorter than trace.timing_min_ms is not kept, a form's own
--                                 time always is.
--   instance_trace_timings_v1     the one way out, the operator's only: per form, how often it was opened and how long
--                                 it took (p50, p95); for one form, where the time went (per kind and name: count,
--                                 total, p95, longest) and its longest spans.
--   trace.timings_per_hour        0..20000 spans per person and hour (0 turns them off), platform scope, default 2000.
--   trace.timing_min_ms           0..10000 ms: a shorter span is not kept, default 50.
--   trace.timings_retention_days  1..90 days, default 14; older spans are deleted when new ones arrive.
--   trace.timings_batch_max       10..1000 spans in one sending, default 200.
-- Refusals: DKN01 nobody signed in, or an assistant's session.

-- ── 1. the feature ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('performanceTraces', null, false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 2. the settings ──
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('trace.timings_per_hour', 'int', '2000'::jsonb, 0, 20000, 'per hour', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'form timings (#4731)', 'How many form timings one signed-in person may send to this installation in an hour, from all their devices together. Further timings in that hour are dropped, never queued or retried. 0 turns form timings off for everybody.'),
('trace.timing_min_ms', 'int', '50'::jsonb, 0, 10000, 'ms', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'form timings (#4731)', 'The shortest span this installation keeps: a part of a form that took less is not stored. A form''s own time to show is always kept.'),
('trace.timings_retention_days', 'int', '14'::jsonb, 1, 90, 'days', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'form timings (#4731)', 'How many days this installation keeps form timings. Older timings are deleted when new ones arrive.'),
('trace.timings_batch_max', 'int', '200'::jsonb, 10, 1000, 'spans', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'form timings (#4731)', 'The most timings one sending may carry. A larger sending is dropped; the app sends in smaller batches.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 3. the spans ──
-- audience: the installation's operator alone (instance_trace_timings_v1); no member, no business reads a span
create table if not exists public.trace_timings (
  id uuid primary key default gen_random_uuid(),
  reported_at timestamptz not null default now(),
  -- the business the form belongs to: never `workspace_id`, which would give its members a read policy
  space_id uuid not null references public.workspaces (id) on delete cascade,
  device_id text not null check (device_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  launch_id text not null check (launch_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  app_version text not null check (char_length(app_version) between 1 and 40),
  schema_version integer check (schema_version >= 0),
  platform text not null check (char_length(platform) between 1 and 40),
  route text not null check (char_length(route) between 1 and 120),
  kind text not null check (kind in ('screen', 'provider', 'rpc', 'task', 'frame')),
  label text not null default '' check (char_length(label) <= 80),
  started_ms integer not null check (started_ms between 0 and 3600000),
  duration_ms integer not null check (duration_ms between 0 and 3600000)
);
select public.ensure_system_columns('trace_timings');
select public.ensure_table_guards('public.trace_timings', null, null);
create index if not exists trace_timings_time on public.trace_timings (reported_at);
create index if not exists trace_timings_route on public.trace_timings (route, reported_at);
create index if not exists trace_timings_sender_time on public.trace_timings (created_by_user, reported_at desc);

-- ── 4. the server's own redaction ──
-- [p_text] without its query or fragment, with every e-mail, uuid and run of three digits or more replaced, and
-- nothing but letters, digits and _ . : / - and spaces left, cut to [p_max].
create or replace function public.trace_clean(p_text text, p_max integer)
returns text
language sql
immutable
set search_path = public
as $fn$
  select left(btrim(regexp_replace(regexp_replace(regexp_replace(regexp_replace(
           split_part(split_part(coalesce(p_text, ''), '?', 1), '#', 1),
           '[^@[:space:]/]+@[^@[:space:]/]+', ':email', 'g'),
           '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'),
           '[0-9]{3,}', ':n', 'g'),
           '[^A-Za-z0-9_.:/ -]', '', 'g')), greatest(p_max, 1))
$fn$;
revoke execute on function public.trace_clean(text, integer) from public, anon, authenticated;

-- ── 5. the one way in ──
-- [p_rows] of one app launch on [p_space_id]: an array of {route, kind, label, started_ms, duration_ms}; [p_meta] the
-- device, the launch, the versions and the platform.
create or replace function public.submit_trace_timings_v1(p_space_id uuid, p_meta jsonb, p_rows jsonb)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $fn$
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
$fn$;
revoke execute on function public.submit_trace_timings_v1(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.submit_trace_timings_v1(uuid, jsonb, jsonb) to authenticated;

-- ── 6. the one way out ──
-- audience: TIME (the window [p_from, p_to) of the spans read)
-- Without [p_route]: every form opened in the window, the slowest first (its p95), with how often and its p50; and the
-- longest tasks. With it: where that form's time went (per kind and name) and its longest spans.
create or replace function public.instance_trace_timings_v1(p_from timestamptz, p_to timestamptz, p_route text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
begin
  perform public.instance_operator_require(false);
  if p_route is null then
    return jsonb_build_object(
      'forms', coalesce((
        select jsonb_agg(f order by (f ->> 'p95_ms')::integer desc nulls last)
          from (select jsonb_build_object('route', t.route, 'opened', count(*),
                         'p50_ms', round(percentile_cont(0.5) within group (order by t.duration_ms))::integer,
                         'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer) as f
                  from public.trace_timings t
                 where t.kind = 'screen' and t.reported_at >= p_from and t.reported_at < p_to
                 group by t.route
                 order by percentile_cont(0.95) within group (order by t.duration_ms) desc
                 limit 200) q), '[]'::jsonb),
      'longest_tasks', coalesce((
        select jsonb_agg(f order by (f ->> 'p95_ms')::integer desc)
          from (select jsonb_build_object('route', t.route, 'kind', t.kind, 'label', t.label, 'count', count(*),
                         'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer,
                         'max_ms', max(t.duration_ms)) as f
                  from public.trace_timings t
                 where t.kind in ('task', 'rpc', 'provider') and t.reported_at >= p_from and t.reported_at < p_to
                 group by t.route, t.kind, t.label
                 order by percentile_cont(0.95) within group (order by t.duration_ms) desc
                 limit 50) q), '[]'::jsonb));
  end if;
  return jsonb_build_object(
    'route', p_route,
    'parts', coalesce((
      select jsonb_agg(f order by (f ->> 'total_ms')::bigint desc)
        from (select jsonb_build_object('kind', t.kind, 'label', t.label, 'count', count(*),
                       'total_ms', sum(t.duration_ms),
                       'p95_ms', round(percentile_cont(0.95) within group (order by t.duration_ms))::integer,
                       'max_ms', max(t.duration_ms),
                       'started_p50_ms', round(percentile_cont(0.5) within group (order by t.started_ms))::integer) as f
                from public.trace_timings t
               where t.route = p_route and t.reported_at >= p_from and t.reported_at < p_to
               group by t.kind, t.label) q), '[]'::jsonb),
    'longest', coalesce((
      select jsonb_agg(jsonb_build_object('kind', t.kind, 'label', t.label, 'started_ms', t.started_ms,
                         'duration_ms', t.duration_ms, 'reported_at', t.reported_at, 'platform', t.platform,
                         'app_version', t.app_version) order by t.duration_ms desc)
        from (select * from public.trace_timings x
               where x.route = p_route and x.kind <> 'screen' and x.reported_at >= p_from and x.reported_at < p_to
               order by x.duration_ms desc limit 20) t), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.instance_trace_timings_v1(timestamptz, timestamptz, text) from public, anon;
grant execute on function public.instance_trace_timings_v1(timestamptz, timestamptz, text) to authenticated;

-- ── 7. the builtin template and its field rows name the feature (generated from the newest int with P4) ──

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1127);
