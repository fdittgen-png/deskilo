-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new tables and functions; an app of the last release reads "moved_away" as another reason, and waking it is refused with a code)
--
-- One business moves from this server to another, or arrives here, and at most one server may write to it at any moment. The old
-- server lets go in one step nobody there can undo, and only that step gives out a secret, the release. Its SHA-256 went to the new
-- server in the last copy, so that server can check the release without asking anybody.
--
--   new server   a place, for one business, used once
--   old server   the owner agrees to the address of the place; the business rests; the last copy is made for the place
--   new server   the copy arrives at rest
--   old server   lets go: "moving_away" becomes "moved_away", then shows the release
--   new server   starts with the release, or hands back; both take the row of the place, so one of them happens
--   old server   goes on only with the code of the hand-back
--
-- Who does it. A step of the operator's tool speaks SQL and cannot sign in. So the operator takes a pass in the app, signed in and
-- with the second factor; it holds for 15 minutes, and each step of the tool names its person in the audit by it. Whoever holds the
-- password of the database can write past every function; the pass is there against mistakes, not against them.
--
-- What is secret stands in plain text only where its own server has to show it again: the release here when a business leaves, the
-- hand-back code here when one arrives. The other server has the SHA-256. The steps of the tool answer a refusal as a value and do not
-- raise it: a raised error writes the statement, with the secret in it, into the log of the database, and undoes the count of the tries.
--
-- The first run of the jobs after the start is the one after a waking (1498): an invoice run and an expense schedule go on from the
-- last date they did, and each date they still owe gets its one entry with its own day; a reminder says only the step due today; a bill
-- for a room, a change of terms, the appointments ahead, a message to another server and the questions to a provider are done with the
-- next run; a reminder of an appointment that is over is dropped; what was to be cleared is cleared. A provider that is not connected
-- on this server yet is not asked.

-- ── settings ─────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('instance.move_rest_minutes', 'int', '120'::jsonb, 0, 10080, 'minutes', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 29 Dec 2026: an upload that was allowed before the rest may still end two hours later', 'How long a business that leaves this server rests before its last copy is made.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 1. the reason, and what the server keeps ────────────────────────────────────────────────────────────────────────
alter table public.businesses_at_rest drop constraint businesses_at_rest_reason_check;
alter table public.businesses_at_rest add constraint businesses_at_rest_reason_check
  check (reason in ('moving_away', 'arrived', 'other', 'moved_away'));
comment on column public.businesses_at_rest.reason is
  'moving_away: it is on its way to another server. moved_away: that server may start it, and only its hand-back wakes it here. arrived: a copy from another server that has not started. other: the note says it.';

-- None of these three names a business by a key: they belong to the server and stay when a business is taken away.
create table public.business_places (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null,
  server uuid not null,
  address text not null check (public.server_origin_valid(address)),
  label text not null check (char_length(label) between 1 and 200),
  country text not null check (public.country_code_ok(country, false)),
  publishable_key text not null check (char_length(publishable_key) between 1 and 2000),
  hand_back text not null,
  made_at timestamptz not null default now(),
  move_id uuid,
  copy_print text check (copy_print ~ '^[0-9a-f]{64}$'),
  release_print text check (release_print ~ '^[0-9a-f]{64}$'),
  arrived_at timestamptz,
  started_at timestamptz,
  handed_back_at timestamptz,
  tries integer not null default 0,
  last_try_at timestamptz,
  constraint business_places_one_end check (started_at is null or handed_back_at is null),
  constraint business_places_arrived check ((arrived_at is null) = (move_id is null or copy_print is null or release_print is null)),
  constraint business_places_start check (started_at is null or arrived_at is not null)
);
create unique index business_places_open on public.business_places (business_id) where started_at is null and handed_back_at is null;
comment on table public.business_places is
  'New server: a place for one business of another server, used once. It belongs to the server and stays when the business is gone.';
comment on column public.business_places.hand_back is 'The code that lets the old server go on; shown only after the copy was given back.';
select public.ensure_system_columns('business_places');

create table public.business_departures (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null,
  business_name text not null,
  place_id uuid not null,
  to_server uuid not null,
  to_address text not null check (public.server_origin_valid(to_address)),
  to_label text not null check (char_length(to_label) between 1 and 200),
  to_country text not null check (public.country_code_ok(to_country, false)),
  to_key text not null check (char_length(to_key) between 1 and 2000),
  hand_back_print text not null check (hand_back_print ~ '^[0-9a-f]{64}$'),
  agreed_at timestamptz not null default now(),
  rest_state jsonb,
  release text,
  copy_print text check (copy_print ~ '^[0-9a-f]{64}$'),
  copy_rows bigint,
  copy_files bigint,
  copied_at timestamptz,
  released_at timestamptz,
  ended_at timestamptz,
  ended_how text check (ended_how in ('replaced', 'handed_back')),
  tries integer not null default 0,
  last_try_at timestamptz,
  constraint business_departures_released check (released_at is null or copy_print is not null),
  constraint business_departures_ended check ((ended_at is null) = (ended_how is null))
);
create unique index business_departures_open on public.business_departures (business_id) where ended_at is null;
-- the number of a place comes from outside: one that is in use, or was, names one departure
create unique index business_departures_place on public.business_departures (place_id) where ended_at is null or released_at is not null;
comment on table public.business_departures is
  'Old server: where a business goes, agreed by its owner, and whether this server has let go. It belongs to the server and stays when the business is gone.';
comment on column public.business_departures.release is
  'What starts the last copy on the new server; shown only after this server has let go, gone when the business is woken.';
comment on column public.business_departures.rest_state is 'How the rest stood when the last copy began: compared before this server lets go.';
select public.ensure_system_columns('business_departures');

create table public.business_move_passes (
  operator uuid primary key references auth.users(id) on delete cascade,
  pass_print text not null unique,
  until timestamptz not null
);
comment on table public.business_move_passes is
  'The SHA-256 of the pass an operator took for the tool, one a person, good for 15 minutes. It belongs to the server.';
select public.ensure_system_columns('business_move_passes');

-- audience: no signed-in person
select public.ensure_table_guards('public.business_places', array['workspaceSettings']);
revoke all on public.business_places from public, anon, authenticated, service_role;
-- audience: no signed-in person
select public.ensure_table_guards('public.business_departures', array['workspaceSettings']);
revoke all on public.business_departures from public, anon, authenticated, service_role;
-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_passes', array['workspaceSettings']);
revoke all on public.business_move_passes from public, anon, authenticated, service_role;

-- ── 2. what the steps share ─────────────────────────────────────────────────────────────────────────────────────────
-- 160 random bits, as text.
create function public.business_move_secret()
returns text language sql volatile set search_path = public as $fn$
  select encode(extensions.gen_random_bytes(20), 'hex')
$fn$;
-- The SHA-256 of a code as a person may have typed it.
create function public.business_move_print(p_code text)
returns text language sql immutable set search_path = public as $fn$
  select encode(sha256(convert_to(lower(btrim(coalesce(p_code, ''))), 'UTF8')), 'hex')
$fn$;
-- A refusal of a step of the tool, as a value.
create function public.business_move_no(p_reason text, p_said text)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object('refused', 'DKR27', 'reason', p_reason, 'said', p_said)
$fn$;
-- Whether the pass is good. It names its person for the audit until the transaction ends.
create function public.business_move_pass_good(p_pass text)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v uuid;
begin
  select p.operator into v from public.business_move_passes p
   where p.pass_print = public.business_move_print(p_pass) and p.until > now()
     and exists (select 1 from public.platform_admins a where a.user_id = p.operator);
  perform set_config('deskilo.move_operator', coalesce(v::text, ''), true);
  return v is not null;
end
$fn$;
create function public.business_move_no_pass()
returns jsonb language sql immutable set search_path = public as $fn$
  select public.business_move_no('pass', 'this pass is not good or is older than 15 minutes: take a new one in the app, Diagnostics, Businesses, At rest')
$fn$;
-- Writes a step into the audit of the server, without any code.
create function public.business_move_note(p_action text, p_detail jsonb)
returns void language sql security definer set search_path = public as $fn$
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_' || p_action,
          'instance_operator:' || coalesce(auth.uid()::text, nullif(current_setting('deskilo.move_operator', true), ''), 'server'), p_detail)
$fn$;
-- How the rest of [p_rooms] stands: since when, the rights used meanwhile, how many reads were recorded, and the files.
create function public.business_move_rest_state(p_rooms uuid[])
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_reads jsonb := '{}';
  v_table text;
  v_n bigint;
begin
  foreach v_table in array public.records_of_access_at_rest() loop
    execute format('select count(*) from public.%I where workspace_id = any ($1)', v_table) into v_n using p_rooms;
    v_reads := v_reads || jsonb_build_object(v_table, v_n);
  end loop;
  return jsonb_build_object('reads', v_reads,
    'rest', (select jsonb_agg(jsonb_build_array(r.workspace_id, r.rested_at, r.rights_used, r.right_last_at) order by r.workspace_id)
               from public.businesses_at_rest r where r.workspace_id = any (p_rooms)),
    'files', (select md5(coalesce(string_agg(concat_ws('|', o.bucket_id, o.name, o.updated_at, o.metadata ->> 'eTag', o.metadata ->> 'size'),
                                             chr(10) order by o.bucket_id, o.name collate "C"), ''))
                from storage.objects o where public.file_business(o.bucket_id, o.name) = any (p_rooms)));
end
$fn$;

-- ── 3. the pass, the owner's yes and what the owner reads ───────────────────────────────────────────────────────────
-- A pass for the tool. A new one ends the one before.
create function public.operator_move_pass_v1()
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_pass text := public.business_move_secret();
  v_until timestamptz := now() + make_interval(mins => 15);
begin
  perform public.instance_operator_require(true);
  delete from public.business_move_passes where until <= now();
  insert into public.business_move_passes (operator, pass_print, until) values (auth.uid(), public.business_move_print(v_pass), v_until)
  on conflict (operator) do update set pass_print = excluded.pass_print, until = excluded.until;
  perform public.business_move_note('move_pass', jsonb_build_object('until', v_until));
  return jsonb_build_object('pass', v_pass, 'until', v_until);
end
$fn$;
comment on function public.operator_move_pass_v1() is
  'For the operator of the server, with the second factor: a pass with which the tool on the command line acts for them for 15 minutes.';

-- The main room of the business, once the caller is known as its owner there and has given the second factor. Who owns only the test
-- room, and who asks for a number nobody has, get the same answer.
create function public.business_move_owner_require(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_main uuid := public.business_rest_main_room(array(
    select w.id from public.workspaces w
     where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id)));
begin
  if auth.uid() is null or not exists (select 1 from public.members m where m.workspace_id = v_main and m.user_id = auth.uid()
                                                                        and m.is_owner and m.status = 'active') then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner decides where the business goes');
  end if;
  if coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'second_factor'), 'confirm with your second factor first');
  end if;
  return v_main;
end
$fn$;

-- The owner agrees that the business goes to the place [p_place], the text of the new server. A yes to another place replaces it, until
-- this server has let go.
create function public.business_move_agree_v1(p_workspace_id uuid, p_place jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  c_id constant text := '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$';
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  v public.business_departures;
begin
  if jsonb_typeof(p_place) is distinct from 'object' or octet_length(p_place::text) > 8000
     or p_place -> 'format' is distinct from '1'::jsonb
     or exists (select 1 from unnest(array['place', 'business', 'server', 'address', 'key', 'name', 'country', 'hand_back']) k
                 where jsonb_typeof(p_place -> k) is distinct from 'string')
     or p_place ->> 'place' !~ c_id or p_place ->> 'business' !~ c_id or p_place ->> 'server' !~ c_id
     or p_place ->> 'hand_back' !~ '^[0-9a-f]{64}$' or not coalesce(public.country_code_ok(p_place ->> 'country', false), false)
     or char_length(p_place ->> 'name') not between 1 and 200 or char_length(p_place ->> 'key') not between 1 and 2000
     or not coalesce(public.server_origin_valid(p_place ->> 'address'), false) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'place_text'), 'this is not the text of a place, or not all of it');
  end if;
  if (p_place ->> 'business')::uuid <> all (v_rooms) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'other_business'), 'this place was made for another business');
  end if;
  if p_place ->> 'address' = public.instance_own_origin() then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'same_server'), 'this place is on this very server');
  end if;
  perform 1 from public.workspaces w where w.id = v_main for share;
  select * into v from public.business_departures d where d.business_id = v_main and d.ended_at is null for update;
  if v.released_at is not null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'released'), 'this server has let the business go already');
  end if;
  if exists (select 1 from public.business_departures d where d.place_id::text = p_place ->> 'place'
                                                        and (d.business_id <> v_main or d.released_at is not null)) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'place_taken'), 'this place is taken or was used before: ask for a new one');
  end if;
  if v.id is null or v.place_id::text <> p_place ->> 'place' then
    update public.business_departures set ended_at = now(), ended_how = 'replaced', release = null where id = v.id;
    begin
    insert into public.business_departures (business_id, business_name, place_id, to_server, to_address, to_label, to_country, to_key, hand_back_print)
    values (v_main, (select w.name from public.workspaces w where w.id = v_main), (p_place ->> 'place')::uuid, (p_place ->> 'server')::uuid,
            p_place ->> 'address', p_place ->> 'name', p_place ->> 'country', p_place ->> 'key', p_place ->> 'hand_back');
    exception when unique_violation then
      -- another business agreed to it at the same moment
      perform public.refuse('DKR27', jsonb_build_object('reason', 'place_taken'), 'this place is taken or was used before: ask for a new one');
    end;
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'business_move_agreed', 'owner:' || auth.uid(),
            jsonb_build_object('business', v_main, 'place', p_place ->> 'place', 'address', p_place ->> 'address'));
  end if;
  return public.business_move_v1(p_workspace_id);
end
$fn$;
comment on function public.business_move_agree_v1(uuid, jsonb) is
  'For the owner, with the second factor: agrees that the business moves to this place on another server.';

-- Where the business goes, for its owner with the second factor. The release is in it once this server has let go.
create function public.business_move_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v public.business_departures;
begin
  select * into v from public.business_departures d
   where d.business_id = v_main and d.ended_at is null;
  if v.id is null then return '{"agreed": false}'; end if;
  return jsonb_build_object('agreed', true, 'agreed_at', v.agreed_at, 'name', v.to_label, 'address', v.to_address, 'country', v.to_country,
                            'released_at', v.released_at, 'release', case when v.released_at is not null then v.release end);
end
$fn$;
comment on function public.business_move_v1(uuid) is
  'For the owner, with the second factor: where the business goes, and the release once this server has let go.';

-- ── 4. the old server ───────────────────────────────────────────────────────────────────────────────────────────────
-- The last copy begins: a new release, which makes every older copy worthless. The answer holds its SHA-256 only.
create function public.business_move_last_copy(p_pass text, p_business uuid, p_place uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rooms uuid[];
  v public.business_departures;
  v_since timestamptz;
  v_minutes integer := (public.setting_value(null, 'instance.move_rest_minutes') #>> '{}')::integer;
  v_left text;
  v_release text := public.business_move_secret();
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  -- held until the end: nobody wakes it meanwhile. Before the row of the departure, as every step takes them
  lock table public.businesses_at_rest in access share mode;
  v_rooms := array(select w.id from public.workspaces w where w.id = p_business or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_business));
  select * into v from public.business_departures d where d.business_id = any (v_rooms) and d.ended_at is null for update;
  if v.id is null or v.place_id is distinct from p_place then
    return public.business_move_no('not_agreed', 'the owner of the business has not agreed to this place');
  end if;
  if v.released_at is not null then return public.business_move_no('released', 'this server has let the business go already: there is no newer copy'); end if;
  select max(r.rested_at) into v_since from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away';
  if (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away') <> cardinality(v_rooms) then
    return public.business_move_no('not_at_rest', 'the business does not rest because it moves: put it to rest first, with that reason');
  end if;
  if v_since > now() - make_interval(mins => v_minutes) then
    return public.business_move_no('too_early', format('it rests since %s and has to rest for %s minutes before its last copy',
                                                       to_char(v_since at time zone 'UTC', 'YYYY-MM-DD HH24:MI "UTC"'), v_minutes));
  end if;
  select string_agg(distinct coalesce(l.peer_name, o.link_id::text), ', ') into v_left
    from public.business_outbox o left join public.remote_business_links l on l.link_id = o.link_id and l.workspace_id = o.workspace_id
   where o.workspace_id = any (v_rooms) and o.state in ('pending', 'sending');
  if v_left is not null then
    return public.business_move_no('message_waits', 'a message still waits for ' || v_left || ': wake the business until it was sent, then begin the rest again');
  end if;
  select string_agg((e ->> 'kind') || ' (' || (e ->> 'count') || ')', ', ') into v_left
    from jsonb_array_elements(public.business_rest_obstacles(v_rooms)) e;
  if v_left is not null then return public.business_move_no('half_done', 'something is half done and has to end first: ' || v_left); end if;
  update public.business_departures
     set release = v_release, rest_state = public.business_move_rest_state(v_rooms), copy_print = null, copy_rows = null, copy_files = null, copied_at = null
   where id = v.id;
  perform public.business_move_note('last_copy', jsonb_build_object('business', v.business_id, 'place', p_place));
  return jsonb_build_object('business', v.business_id, 'place', p_place, 'server', v.to_server, 'release', public.business_move_print(v_release));
end
$fn$;

-- The last copy is whole. Nothing happens when a newer one began meanwhile.
create function public.business_move_copied(p_business uuid, p_place uuid, p_release_print text, p_copy_print text, p_rows bigint, p_files bigint)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  update public.business_departures set copy_print = p_copy_print, copy_rows = p_rows, copy_files = p_files, copied_at = now()
   where business_id = p_business and place_id = p_place and ended_at is null and released_at is null and copy_print is null
     and public.business_move_print(release) = p_release_print;
  if not found then
    return public.business_move_no('newer_copy', 'a newer copy was begun, or the business was woken: this copy can never start');
  end if;
  return '{"copied": true}';
end
$fn$;

-- This server lets go of the business. The answer never holds the release: that is asked for after the commit.
create function public.business_move_let_go(p_pass text, p_receipt jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_departures;
  v_rooms uuid[];
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  if jsonb_typeof(p_receipt) is distinct from 'object' or octet_length(p_receipt::text) > 4000 or p_receipt -> 'format' is distinct from '1'::jsonb then
    return public.business_move_no('receipt_text', 'this is not a receipt, or not all of it');
  end if;
  select * into v from public.business_departures d
   where d.place_id::text = p_receipt ->> 'place' and d.business_id::text = p_receipt ->> 'business' and d.ended_at is null;
  if v.id is null then return public.business_move_no('receipt_place', 'no business of this server goes to the place of this receipt'); end if;
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = v.business_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v.business_id));
  -- the lock of the rest before the row of the departure, as waking takes them
  begin
    perform public.business_rest_lock(v_rooms);
  exception when sqlstate 'DKR25' then
    return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
  end;
  select * into v from public.business_departures d where d.id = v.id and d.ended_at is null for update;
  if v.id is null or v.copy_print is null or v.release is null then
    return public.business_move_no('no_copy', 'there is no last copy, or the business was woken after it: make a new last copy');
  end if;
  if (p_receipt ->> 'server', p_receipt ->> 'copy', p_receipt ->> 'release', p_receipt ->> 'rows', p_receipt ->> 'files')
     is distinct from (v.to_server::text, v.copy_print, public.business_move_print(v.release), v.copy_rows::text, v.copy_files::text) then
    return public.business_move_no('receipt', 'this receipt is not the one of the last copy: that copy has to arrive there first');
  end if;
  if v.released_at is not null then return jsonb_build_object('released_at', v.released_at, 'again', true); end if;
  if (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away') <> cardinality(v_rooms)
     or public.business_move_rest_state(v_rooms) is distinct from v.rest_state then
    return public.business_move_no('changed', 'something changed after the last copy began (a person left or was erased, a record was read, a file '
                                              || 'changed, or it was woken): make a new last copy');
  end if;
  if public.business_rest_obstacles(v_rooms) <> '[]'::jsonb then
    return public.business_move_no('half_done', 'something of the business is half done: nothing was changed');
  end if;
  update public.businesses_at_rest set reason = 'moved_away' where workspace_id = any (v_rooms);
  update public.business_departures set released_at = now() where id = v.id returning * into v;
  perform public.business_move_note('let_go', jsonb_build_object('business', v.business_id, 'place', v.place_id, 'address', v.to_address));
  return jsonb_build_object('released_at', v.released_at, 'again', false);
end
$fn$;

-- The release of a business this server has let go, for the tool.
create function public.business_move_release(p_pass text, p_business uuid, p_place uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_departures;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_departures d
   where d.business_id = p_business and d.place_id = p_place and d.ended_at is null and d.released_at is not null;
  if v.id is null then return public.business_move_no('not_released', 'this server has not let go of the business'); end if;
  return jsonb_build_object('release', v.release, 'business', v.business_id, 'name', v.business_name, 'address', v.to_address, 'released_at', v.released_at);
end
$fn$;

-- Which of the departures [p_left], each a business and its place, this server does not know: a restore brought the business back.
create function public.business_move_left(p_left jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(e -> 'place' order by e ->> 'place'), '[]') from jsonb_array_elements(p_left) e
   where not exists (select 1 from public.business_departures d where d.place_id::text = e ->> 'place' and d.business_id::text = e ->> 'business'
                       and (d.released_at is not null or d.ended_how = 'handed_back'))
$fn$;

-- The business goes on here, with the code the new server gave out when it handed the copy back.
create function public.business_move_wake(p_pass text, p_business uuid, p_place uuid, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_departures;
  v_rooms uuid[];
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = p_business or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_business));
  if cardinality(v_rooms) > 0 then
    begin
      perform public.business_rest_lock(v_rooms);
    exception when sqlstate 'DKR25' then
      return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
    end;
  end if;
  -- the index on the place lets at most one departure be let go to it
  select * into v from public.business_departures d
   where d.business_id = any (v_rooms) and d.place_id = p_place and d.released_at is not null for update;
  if v.id is null then
    return public.business_move_no('not_released', 'this server has not let go of a business to that place: wake it in the app');
  end if;
  if v.tries >= 10 and v.last_try_at > now() - make_interval(hours => 1) then
    return public.business_move_no('tries', 'too many wrong codes: wait an hour');
  end if;
  if public.business_move_print(p_code) <> v.hand_back_print then
    update public.business_departures set tries = case when last_try_at > now() - make_interval(hours => 1) then tries + 1 else 1 end, last_try_at = now() where id = v.id;
    return public.business_move_no('code', 'this is not the code of the hand-back');
  end if;
  if v.ended_at is not null then return jsonb_build_object('ended_at', v.ended_at, 'again', true); end if;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms) and reason = 'moved_away';
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  update public.business_departures set ended_at = now(), ended_how = 'handed_back', release = null where id = v.id returning * into v;
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', 'moved_away', 'place', p_place));
  return jsonb_build_object('ended_at', v.ended_at, 'again', false);
end
$fn$;

-- ── 5. the new server ───────────────────────────────────────────────────────────────────────────────────────────────
-- Makes the place, or gives the open one of this business again. The answer is the text the owner agrees to on the old server.
create function public.business_move_place(p_pass text, p_business uuid, p_label text, p_country text, p_key text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_places;
  v_address text := public.instance_own_origin();
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  if v_address is null then return public.business_move_no('no_address', 'this server does not know its own https address yet: set it up first'); end if;
  if exists (select 1 from public.workspaces w where w.id = p_business) then
    return public.business_move_no('is_here', 'a business with this number is on this server');
  end if;
  if coalesce(char_length(btrim(p_label)), 0) not between 1 and 200 or not coalesce(public.country_code_ok(p_country, false), false)
     or coalesce(char_length(p_key), 0) not between 1 and 2000 then
    return public.business_move_no('place_words', 'give the name of this server, its country as two capitals and its publishable key');
  end if;
  insert into public.business_places (business_id, server, address, label, country, publishable_key, hand_back)
  values (p_business, public.installation_id(), v_address, btrim(p_label), p_country, p_key, public.business_move_secret())
  on conflict (business_id) where started_at is null and handed_back_at is null do nothing
  returning * into v;
  if v.id is null then
    select * into v from public.business_places p where p.business_id = p_business and p.started_at is null and p.handed_back_at is null;
  else
    perform public.business_move_note('place_made', jsonb_build_object('business', p_business, 'place', v.id));
  end if;
  return jsonb_build_object('format', 1, 'place', v.id, 'business', v.business_id, 'server', v.server, 'address', v.address, 'key', v.publishable_key,
                            'name', v.label, 'country', v.country, 'hand_back', public.business_move_print(v.hand_back));
end
$fn$;

-- Why the copy for [p_place] cannot come in here, or null.
create function public.business_move_place_problem(p_place uuid, p_server uuid, p_rooms uuid[])
returns text language sql stable security definer set search_path = public as $fn$
  select case when p.id is null or p.server <> p_server then 'the copy was made for a place that is not on this server'
              when p.server <> public.installation_id() or p.address is distinct from public.instance_own_origin()
                then 'the place was made under another address: this is not the server it belongs to'
              when p.business_id <> all (p_rooms) then 'the place was made for another business'
              when p.started_at is not null then 'the place is used up: its business started'
              when p.handed_back_at is not null then 'the place is closed: its copy was handed back'
              when p.arrived_at is not null then 'another copy lies at this place' end
    from (select 1) one left join public.business_places p on p.id = p_place
$fn$;

-- The copy came in, in the transaction of the caller: the place is taken.
create function public.business_move_arrive(p_place uuid, p_server uuid, p_rooms uuid[], p_move uuid, p_copy_print text, p_release_print text)
returns text language plpgsql security definer set search_path = public as $fn$
declare
  v_problem text;
begin
  perform 1 from public.business_places p where p.id = p_place for update;
  v_problem := public.business_move_place_problem(p_place, p_server, p_rooms);
  if v_problem is null then
    update public.business_places set move_id = p_move, copy_print = p_copy_print, release_print = p_release_print, arrived_at = now() where id = p_place;
  end if;
  return v_problem;
end
$fn$;

-- Starts the business of a place with the release of the old server.
create function public.business_move_start(p_pass text, p_place uuid, p_release text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_places;
  v_rooms uuid[];
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place for update;
  if v.id is null then return public.business_move_no('no_place', 'there is no such place on this server'); end if;
  if v.server <> public.installation_id() or v.address is distinct from public.instance_own_origin() then
    return public.business_move_no('other_server', 'the place was made under another address: this is not the server it belongs to');
  end if;
  if v.handed_back_at is not null then return public.business_move_no('handed_back', 'the copy was handed back: the place is closed'); end if;
  if v.arrived_at is null then return public.business_move_no('not_arrived', 'no copy has arrived at this place'); end if;
  if v.tries >= 10 and v.last_try_at > now() - make_interval(hours => 1) then return public.business_move_no('tries', 'too many wrong codes: wait an hour'); end if;
  if public.business_move_print(p_release) <> v.release_print then
    update public.business_places set tries = case when last_try_at > now() - make_interval(hours => 1) then tries + 1 else 1 end, last_try_at = now() where id = v.id;
    return public.business_move_no('release', 'this release does not fit the copy that lies here');
  end if;
  if v.started_at is not null then return jsonb_build_object('started_at', v.started_at, 'again', true); end if;
  v_rooms := array(select m.workspace_id from public.business_moves m where m.id = v.move_id and m.copy_fingerprint = v.copy_print order by m.workspace_id);
  begin
    perform public.business_rest_lock(v_rooms);
  exception when sqlstate 'DKR25' then
    return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
  end;
  if cardinality(v_rooms) = 0
     or (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'arrived') <> cardinality(v_rooms) then
    return public.business_move_no('not_arrived', 'the business of this place does not lie here as it arrived');
  end if;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms);
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  update public.business_places set started_at = now() where id = v.id returning * into v;
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', 'arrived', 'place', v.id));
  return jsonb_build_object('started_at', v.started_at, 'again', false);
end
$fn$;

-- Closes the place for good. The caller takes the copy away in the same transaction, then asks for the code.
create function public.business_move_hand_back(p_pass text, p_place uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_places;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place for update;
  if v.id is null then return public.business_move_no('no_place', 'there is no such place on this server'); end if;
  if v.started_at is not null then return public.business_move_no('started', 'the business started here: only a new move leads back'); end if;
  if v.handed_back_at is null then
    update public.business_places set handed_back_at = now() where id = v.id;
    perform public.business_move_note('handed_back', jsonb_build_object('business', v.business_id, 'place', v.id));
  end if;
  return jsonb_build_object('move', v.move_id, 'again', v.handed_back_at is not null);
end
$fn$;

-- The code of a hand-back that is done and whose copy is gone.
create function public.business_move_hand_back_code(p_pass text, p_place uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.business_places;
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place;
  if v.handed_back_at is null or exists (select 1 from public.business_moves m where m.id = v.move_id) then
    return public.business_move_no('not_handed_back', 'the copy was not handed back');
  end if;
  return jsonb_build_object('code', v.hand_back, 'place', v.id, 'handed_back_at', v.handed_back_at);
end
$fn$;

-- ── 6. waking ───────────────────────────────────────────────────────────────────────────────────────────────────────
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
-- Waking before this server let go destroys the release, so the last copy can never start; afterwards waking is refused.
select pg_temp.patch('public.operator_wake_business_v1(uuid)', array[
  [$a$  if v.reason = 'arrived' then$a$,
  $a$  if v.reason = 'moved_away' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'moved_away'),
                          'this server has let the business go: it goes on here only with the code of the hand-back from the new server');
  end if;
  if v.reason = 'arrived' then$a$],
  [$a$  delete from public.businesses_at_rest where workspace_id = any (v_rooms);$a$,
  $a$  update public.business_departures set release = null, rest_state = null, copy_print = null, copy_rows = null, copy_files = null, copied_at = null
   where business_id = any (v_rooms) and ended_at is null and released_at is null;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms);$a$]]);
-- A step of the tool has no signed-in person: the pass names them.
select pg_temp.patch('public.business_rest_note(uuid[], text, jsonb)', array[
  [$a$'instance_operator:' || auth.uid()$a$,
  $a$'instance_operator:' || coalesce(auth.uid()::text, nullif(current_setting('deskilo.move_operator', true), ''))$a$]]);

-- ── 7. who may call ─────────────────────────────────────────────────────────────────────────────────────────────────
revoke execute on function public.business_move_secret() from public, anon, authenticated, service_role;
revoke execute on function public.business_move_print(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_no(text, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_pass_good(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_no_pass() from public, anon, authenticated, service_role;
revoke execute on function public.business_move_note(text, jsonb) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_rest_state(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.operator_move_pass_v1() from public, anon;
grant execute on function public.operator_move_pass_v1() to authenticated;
revoke execute on function public.business_move_owner_require(uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_agree_v1(uuid, jsonb) from public, anon;
grant execute on function public.business_move_agree_v1(uuid, jsonb) to authenticated;
revoke execute on function public.business_move_v1(uuid) from public, anon;
grant execute on function public.business_move_v1(uuid) to authenticated;
revoke execute on function public.business_move_last_copy(text, uuid, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_copied(uuid, uuid, text, text, bigint, bigint) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_let_go(text, jsonb) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_release(text, uuid, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_left(jsonb) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_wake(text, uuid, uuid, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_place(text, uuid, text, text, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_place_problem(uuid, uuid, uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_arrive(uuid, uuid, uuid[], uuid, text, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_start(text, uuid, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_hand_back(text, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_hand_back_code(text, uuid) from public, anon, authenticated, service_role;
comment on function public.business_move_secret() is 'A new code of 160 random bits.';
comment on function public.business_move_print(text) is 'The SHA-256 of a code of a move.';
comment on function public.business_move_no(text, text) is 'A refusal of a step of the tool, as a value.';
comment on function public.business_move_pass_good(text) is 'Whether a pass of the tool is good; names its person for the audit.';
comment on function public.business_move_no_pass() is 'The refusal of a pass.';
comment on function public.business_move_note(text, jsonb) is 'Notes a step of a move in the audit of the server.';
comment on function public.business_move_rest_state(uuid[]) is 'How the rest of a business stands, to compare it later.';
comment on function public.business_move_owner_require(uuid) is 'Refuses who does not own the business or gave no second factor.';
comment on function public.business_move_last_copy(text, uuid, uuid) is 'Tool, old server: the last copy begins.';
comment on function public.business_move_copied(uuid, uuid, text, text, bigint, bigint) is 'Tool, old server: the last copy is whole.';
comment on function public.business_move_let_go(text, jsonb) is 'Tool, old server: lets the business go, for good.';
comment on function public.business_move_release(text, uuid, uuid) is 'Tool, old server: the release, once it has let go.';
comment on function public.business_move_left(jsonb) is 'Tool, old server: which of these places it does not know as left.';
comment on function public.business_move_wake(text, uuid, uuid, text) is 'Tool, old server: goes on with the code of the hand-back.';
comment on function public.business_move_place(text, uuid, text, text, text) is 'Tool, new server: makes a place for one business.';
comment on function public.business_move_place_problem(uuid, uuid, uuid[]) is 'Why a copy cannot come to a place, or null.';
comment on function public.business_move_arrive(uuid, uuid, uuid[], uuid, text, text) is 'Tool, new server: the copy takes its place.';
comment on function public.business_move_start(text, uuid, text) is 'Tool, new server: starts the business with the release.';
comment on function public.business_move_hand_back(text, uuid) is 'Tool, new server: closes the place for good.';
comment on function public.business_move_hand_back_code(text, uuid) is 'Tool, new server: the code of a finished hand-back.';

select public.set_deskilo_schema_version(1504);
