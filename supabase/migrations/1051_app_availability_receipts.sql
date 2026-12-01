-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #3732 (K5) -- the support window counts from when a newer app is AVAILABLE on every channel this installation
-- promises, never from an upload or a tag (the decision of 11 November 2026, point 2). The order stays: widen the
-- server, make the app available, wait the window, then end the old contract by raising the app floor
-- (deskilo_app_floor(), 0900) in a migration of its own.
--   1. apps.promises_<channel>: six platform settings, off by default, one per channel the apps are distributed on.
--      Nothing promised: no floor raise is ever due.
--   2. app_availability_receipts: since when an app of a compatibility number is available on a channel, and the
--      evidence (a store listing, a release page, a served commit). Platform data, entered by the platform owner where
--      no interface proves it. Append-only: a correction is a new receipt that names the one it corrects, never an
--      update, so a replaced release cannot move the window silently; a receipt is never deleted.
--   3. record_app_availability_v1 and app_availability_v1: the platform owner records and reads them.
--   4. app_floor_raise_earliest(n): the first day the floor may be raised to n -- the day an app of n or newer became
--      available on the LAST promised channel, plus apps.support_window_days; null while a promised channel has no
--      receipt. app_floor_raise_check(n): what a floor-raising migration calls first; it refuses (DKY01) before that
--      day. The platform's day is UTC: the platform has no workspace and so no workspace day.
-- Refusals: DKN01 not the platform owner; DKY01 the floor may not be raised yet; DKY02 a receipt is never changed or
-- deleted; DKY03 a receipt that cannot be recorded (the detail names the field).

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('apps.promises_web', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on the web app. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.'),
('apps.promises_android_play', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on Google Play. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.'),
('apps.promises_android_fdroid', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on F-Droid. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.'),
('apps.promises_ios', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on the App Store. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.'),
('apps.promises_macos', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on the macOS app. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.'),
('apps.promises_windows', 'bool', 'false'::jsonb, null, null, '', 'compatibility', array['platform'], 'workspaceSettings', null, true, null, 'availability receipts (#3732)', 'Whether this installation promises its apps on the Windows app. The oldest app accepted is raised only once a newer app has been available on every promised channel for the support window, counted from the availability receipts.')
on conflict (key) do nothing;
-- END GENERATED SEED

create table public.app_availability_receipts (
  id uuid primary key default gen_random_uuid(),
  compatibility_number int not null check (compatibility_number >= 1),
  channel text not null check (channel in (
    -- BEGIN APP CHANNELS (app_channels_test compares these with the settings and the app's AppChannel)
    'web', 'android_play', 'android_fdroid', 'ios', 'macos', 'windows'
    -- END APP CHANNELS
  )),
  available_since date not null,
  evidence text not null check (char_length(btrim(evidence)) between 1 and 500),
  corrects_id uuid references public.app_availability_receipts (id)
);
select public.ensure_system_columns('app_availability_receipts');
select public.ensure_table_guards('public.app_availability_receipts');
create index app_availability_receipts_number_channel on public.app_availability_receipts (compatibility_number, channel);

comment on table public.app_availability_receipts is
  '#3732 -- since when an app of a compatibility number is available on a distribution channel, with its evidence. Append-only.';

create or replace function public.app_availability_receipts_append_only()
returns trigger language plpgsql set search_path = public as $fn$
begin
  perform public.refuse('DKY02', jsonb_build_object('receipt', old.id), 'an availability receipt is never changed or deleted');
  return null;
end;
$fn$;
revoke execute on function public.app_availability_receipts_append_only() from public, anon, authenticated;
create trigger app_availability_receipts_append_only
  before update or delete on public.app_availability_receipts
  for each row execute function public.app_availability_receipts_append_only();

-- The platform's day: UTC, named once.
create or replace function public.platform_today()
returns date language sql stable set search_path = public as $fn$
  select (now() at time zone 'UTC')::date
$fn$;
revoke execute on function public.platform_today() from public, anon, authenticated;

-- The channels this installation promises: the apps.promises_<channel> settings that are on.
create or replace function public.app_promised_channels()
returns text[] language sql stable security definer set search_path = public as $fn$
  select coalesce(array_agg(substr(d.key, length('apps.promises_') + 1) order by d.key), '{}')
    from public.setting_definitions d
   where d.key like 'apps.promises\_%'
     and coalesce((public.setting_value(null, d.key))::text = 'true', false)
$fn$;
revoke execute on function public.app_promised_channels() from public, anon, authenticated;

create or replace function public.app_floor_raise_earliest(p_number int)
returns date language sql stable security definer set search_path = public as $fn$
  with promised as (
    select unnest(public.app_promised_channels()) as channel
  ), per_receipt as (
    -- a (number, channel) is available since the latest of its receipts: a correction never makes it earlier
    select r.compatibility_number, r.channel, max(r.available_since) as since
      from public.app_availability_receipts r
     group by r.compatibility_number, r.channel
  ), per_channel as (
    -- a channel carries the raise from the first day an app of p_number or newer was available on it
    select p.channel,
           (select min(x.since) from per_receipt x where x.channel = p.channel and x.compatibility_number >= p_number) as since
      from promised p
  )
  select case
           when p_number is null or not exists (select 1 from promised)
             or exists (select 1 from per_channel where since is null) then null
           else (select max(since) from per_channel)
                + (public.setting_value(null, 'apps.support_window_days'))::text::int
         end
$fn$;
revoke execute on function public.app_floor_raise_earliest(int) from public, anon, authenticated;

create or replace function public.app_floor_raise_check(p_number int)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_earliest date := public.app_floor_raise_earliest(p_number);
begin
  if v_earliest is null or public.platform_today() < v_earliest then
    perform public.refuse('DKY01',
      jsonb_build_object('number', p_number, 'earliest', v_earliest, 'promised', public.app_promised_channels()),
      'the app floor may not be raised yet');
  end if;
end;
$fn$;
revoke execute on function public.app_floor_raise_check(int) from public, anon, authenticated;

create or replace function public.record_app_availability_v1(
  p_number int, p_channel text, p_since date, p_evidence text, p_corrects uuid default null
) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_old public.app_availability_receipts;
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner records app availability');
  end if;
  if p_number is null or p_number < 1 then
    perform public.refuse('DKY03', jsonb_build_object('field', 'number'), 'a compatibility number is needed');
  end if;
  if p_channel is null or p_channel not in (
    -- BEGIN APP CHANNELS
    'web', 'android_play', 'android_fdroid', 'ios', 'macos', 'windows'
    -- END APP CHANNELS
  ) then
    perform public.refuse('DKY03', jsonb_build_object('field', 'channel'), 'an unknown channel');
  end if;
  if p_since is null or p_since > public.platform_today() then
    perform public.refuse('DKY03', jsonb_build_object('field', 'since'), 'an availability date that has not come yet');
  end if;
  if char_length(btrim(coalesce(p_evidence, ''))) not between 1 and 500 then
    perform public.refuse('DKY03', jsonb_build_object('field', 'evidence'), 'the evidence is needed, at most 500 characters');
  end if;
  if p_corrects is not null then
    select * into v_old from public.app_availability_receipts where id = p_corrects;
    if v_old.id is null or v_old.compatibility_number <> p_number or v_old.channel <> p_channel then
      perform public.refuse('DKY03', jsonb_build_object('field', 'corrects'),
        'a correction names a receipt of the same number and channel');
    end if;
  end if;
  insert into public.app_availability_receipts (compatibility_number, channel, available_since, evidence, corrects_id)
  values (p_number, p_channel, p_since, btrim(p_evidence), p_corrects)
  returning id into v_id;
  return jsonb_build_object('receipt_id', v_id, 'earliest', public.app_floor_raise_earliest(p_number));
end;
$fn$;
revoke execute on function public.record_app_availability_v1(int, text, date, text, uuid) from public, anon;
grant execute on function public.record_app_availability_v1(int, text, date, text, uuid) to authenticated;

create or replace function public.app_availability_v1()
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner reads app availability');
  end if;
  return jsonb_build_object(
    'promised', to_jsonb(public.app_promised_channels()),
    'window_days', public.setting_value(null, 'apps.support_window_days'),
    'today', public.platform_today(),
    'receipts', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', r.id, 'number', r.compatibility_number, 'channel', r.channel,
               'since', r.available_since, 'evidence', r.evidence, 'corrects', r.corrects_id,
               'recorded', r.created_datetime)
             order by r.compatibility_number desc, r.channel, r.created_datetime)
        from public.app_availability_receipts r), '[]'::jsonb),
    'earliest', coalesce((
      select jsonb_object_agg(n.number::text, public.app_floor_raise_earliest(n.number))
        from (select distinct compatibility_number as number from public.app_availability_receipts) n), '{}'::jsonb));
end;
$fn$;
revoke execute on function public.app_availability_v1() from public, anon;
grant execute on function public.app_availability_v1() to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1051);
