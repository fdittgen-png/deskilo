-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions and a column of the server; an app of the last release does not ask, and reads the moved business as one at rest)
--
-- What this server says of a business it has let go: its members read where it is now, by their own sign-in, and are told once by push.
-- From the release on strangers see nothing of it any more: neither its public card, nor its free places, nor its dates in the calendar
-- feeds of its members. No row is taken away for that: the reads ask how the business rests, so a hand-back shows everything again.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;

-- ── 1. where it is now ──────────────────────────────────────────────────────────────────────────────────────────────
-- Whether this server has let the business of the room [p_workspace_id] go.
create function public.business_moved_away(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.businesses_at_rest r where r.workspace_id = p_workspace_id and r.reason = 'moved_away')
$fn$;
revoke execute on function public.business_moved_away(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_away(uuid) is
  'Whether this server has let this business go to another one: then strangers read nothing of it here.';

-- For whoever is a member and has not left, paused or still waiting too. Never the release, nor what a code is compared with. A
-- stranger gets the same refusal for a business that moved, for one that did not and for a number nobody has.
create function public.business_moved_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.business_departures;
begin
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                                        and m.status <> 'exited') then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  if public.business_moved_away(p_workspace_id) then
    select d.* into v from public.business_departures d
     where d.ended_at is null and d.released_at is not null
       and d.business_id in (select w.id from public.workspaces w
                              where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  end if;
  if v.id is null then return '{"moved": false}'; end if;
  return jsonb_build_object('moved', true, 'name', v.to_label, 'address', v.to_address, 'country', v.to_country, 'key', v.to_key,
                            'server', v.to_server, 'moved_at', v.released_at);
end
$fn$;
revoke execute on function public.business_moved_v1(uuid) from public, anon;
grant execute on function public.business_moved_v1(uuid) to authenticated;
comment on function public.business_moved_v1(uuid) is
  'For members: whether this server has let their business go, and on which server it is since when.';

-- ── 2. what strangers no longer read ────────────────────────────────────────────────────────────────────────────────
select pg_temp.patch('public.public_workspace_listing()', array[
  [$a$   where not public.mcp_is_delegated()$a$,
  $a$   where not public.mcp_is_delegated()
     and not public.business_moved_away(w.id)$a$]]);
select pg_temp.patch('public.space_host_roster(uuid)', array[
  [$a$     or not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace) then$a$,
  $a$     or public.business_moved_away(p_workspace)
     or not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace) then$a$]]);
select pg_temp.patch('public.public_availability_read(uuid, timestamp with time zone, timestamp with time zone, text, integer)', array[
  [$a$public.feature_effective(w.id, 'publicListings');$a$,
  $a$public.feature_effective(w.id, 'publicListings') and not public.business_moved_away(w.id);$a$]]);
select pg_temp.patch('public.me_calendar_feed_read_v1(text)', array[
  [$a$       where case
$a$,
  $a$       where coalesce(x.i ->> 'business_id', '') not in (select r.workspace_id::text from public.businesses_at_rest r where r.reason = 'moved_away')
         and case
$a$]]);

-- ── 3. told once ────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.business_departures add column told_at timestamptz;
comment on column public.business_departures.told_at is 'When the members were told by push that the business has moved: once, never again.';

-- Hands the message to the push function. Letting go never fails because of it: without push nothing is sent.
create function public.business_moved_push(p_departure uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_cfg public.push_config;
begin
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then return; end if;
  perform net.http_post(url := v_cfg.functions_url || '/send-push', headers := public.push_delivery_headers(v_cfg.anon_key),
                        body := jsonb_build_object('departure_id', p_departure), timeout_milliseconds := 5000);
exception when others then
  raise warning 'the members could not be told that their business has moved: %', sqlstate;
end
$fn$;
revoke execute on function public.business_moved_push(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_push(uuid) is 'Hands the message that a business has moved to the push function.';

-- Whom the push function tells, given out once. Nobody, when they were told already or the business is back.
create function public.business_moved_recipients_v1(p_departure uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_departures;
begin
  update public.business_departures set told_at = now()
   where id = p_departure and told_at is null and released_at is not null and ended_at is null
  returning * into v;
  if v.id is null then return null; end if;
  return jsonb_build_object('workspace_id', v.business_id, 'members', coalesce(
    (select jsonb_agg(m.id order by m.id) from public.members m
      where m.workspace_id = v.business_id and m.user_id is not null and m.status <> 'exited'), '[]'::jsonb));
end
$fn$;
revoke execute on function public.business_moved_recipients_v1(uuid) from public, anon, authenticated;
grant execute on function public.business_moved_recipients_v1(uuid) to service_role;
comment on function public.business_moved_recipients_v1(uuid) is
  'For the push function alone: the members to tell that their business has moved, given out once.';

select pg_temp.patch('public.business_move_let_go(text, jsonb)', array[
  [$a$  perform public.business_move_note('let_go',$a$,
  $a$  perform public.business_moved_push(v.id);
  perform public.business_move_note('let_go',$a$]]);

select public.set_deskilo_schema_version(1506);
