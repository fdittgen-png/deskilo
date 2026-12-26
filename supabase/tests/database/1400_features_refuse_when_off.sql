-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A function that is switched off is refused by the server, not only hidden by the app. One table names every function a
-- person or a device calls for it, with a valid call, and says whether it refuses (works is null) or goes on working and
-- why. Each call runs alone and leaves nothing behind. With the switch on every call goes through; with it off a
-- refusing one answers DKG01 with the key of the switch, a working one still goes through, and somebody without the
-- right hears that first and learns nothing about the switch.
begin;
select plan(102);

create temp table door (n int primary key, feature text, name text, who text, call text, works text);
insert into door (n, feature, name, who, call, works) values
 (1, 'managedProfiles', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada","last_name":"New"}')$c$,
  null),
 (2, 'managedProfiles', 'update_managed_identity', 'a1',
  $c$select public.update_managed_identity('00000000-0000-4000-8000-0000005470c5', '{"first_name":"Ada","last_name":"Corrected"}')$c$,
  'it corrects a member who is there'),
 (3, 'managedProfileAccess', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada"}', '{"roles":["owner"]}')$c$,
  null),
 (4, 'managedProfileAccess', 'create_managed_member', 'a1',
  $c$select public.create_managed_member('00000000-0000-4000-8000-0000005470b1', '{"first_name":"Ada"}', '{"roles":null,"members":[]}')$c$,
  'a new profile that names nobody uses no list of names'),
 (5, 'managedProfileAccess', 'set_managed_access', 'a1',
  $c$select public.set_managed_access('00000000-0000-4000-8000-0000005470c5', '{"members":["00000000-0000-4000-8000-0000005470c2"]}')$c$,
  null),
 (6, 'managedProfileAccess', 'set_managed_access', 'a1',
  $c$select public.set_managed_access('00000000-0000-4000-8000-0000005470c5', '{}')$c$,
  'it takes every name away'),
 (7, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c3', 'active')$c$,
  null),
 (8, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c3', 'passive')$c$,
  null),
 (9, 'coOwner', 'set_co_owner', 'a1',
  $c$select public.set_co_owner('00000000-0000-4000-8000-0000005470c2', 'none')$c$,
  'it ends an appointment'),
 (10, 'coOwner', 'activate_co_owner', 'a1',
  $c$select public.activate_co_owner('00000000-0000-4000-8000-0000005470c2')$c$,
  'it acts on somebody who was appointed while the switch was on'),
 (11, 'nfcBadges', 'register_nfc_badge', 'a1',
  $c$select public.register_nfc_badge('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3', '04a1b2c3d4')$c$,
  null),
 (12, 'nfcBadges', 'register_my_nfc_badge', 'a1',
  $c$select public.register_my_nfc_badge('00000000-0000-4000-8000-0000005470b1', '04a1b2c3d5')$c$,
  null),
 (13, 'qrBadges', 'issue_member_badge', 'a1',
  $c$select public.issue_member_badge('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (14, 'qrBadges', 'issue_my_badge', 'a1',
  $c$select public.issue_my_badge('00000000-0000-4000-8000-0000005470b1')$c$,
  null),
 (15, 'nfcBadges', 'revoke_member_badge', 'a1',
  $c$select public.revoke_member_badge('00000000-0000-4000-8000-0000005470e1')$c$,
  'it ends a badge'),
 (16, 'qrBadges', 'revoke_my_badge', 'a1',
  $c$select public.revoke_my_badge('00000000-0000-4000-8000-0000005470e1')$c$,
  'it ends a badge'),
 (17, 'badgeSignIn', 'set_badge_auth_enabled', 'a1',
  $c$select public.set_badge_auth_enabled('00000000-0000-4000-8000-0000005470e1', true)$c$,
  null),
 (18, 'badgeSignIn', 'set_badge_auth_enabled', 'a1',
  $c$select public.set_badge_auth_enabled('00000000-0000-4000-8000-0000005470e1', false)$c$,
  'it takes the sign-in away from a badge'),
 (19, 'badgeSignIn', 'set_badge_pin', 'a1',
  $c$select public.set_badge_pin('483920')$c$,
  'the PIN belongs to the account, not to one business, and the second person at a till is asked for it too'),
 (20, 'badgeSignIn', 'clear_badge_pin', 'a1',
  $c$select public.clear_badge_pin()$c$,
  'it takes the PIN away'),
 (21, 'kioskMode', 'set_member_kiosk', 'a1',
  $c$select public.set_member_kiosk('00000000-0000-4000-8000-0000005470c3', true)$c$,
  null),
 (22, 'kioskMode', 'set_member_kiosk', 'a1',
  $c$select public.set_member_kiosk('00000000-0000-4000-8000-0000005470c4', false)$c$,
  'it ends a kiosk account'),
 (23, 'kioskMode', 'unset_my_kiosk', 'a4',
  $c$select public.unset_my_kiosk('00000000-0000-4000-8000-0000005470b1')$c$,
  'it ends a kiosk account'),
 (24, 'roleManagement', 'request_matrix_change', 'a1',
  $c$select public.request_matrix_change('00000000-0000-4000-8000-0000005470b1', 'member', array['makeReservations'])$c$,
  null),
 (25, 'roleManagement', 'request_matrix_permission', 'a1',
  $c$select public.request_matrix_permission('00000000-0000-4000-8000-0000005470b1', 'member', 'makeReservations', true)$c$,
  null),
 (26, 'memberNotifications', 'create_group_conversation', 'a1',
  $c$select public.create_group_conversation('00000000-0000-4000-8000-0000005470b1', 'New group', array['00000000-0000-4000-8000-0000005470c2']::uuid[])$c$,
  null),
 (27, 'memberNotifications', 'direct_conversation', 'a1',
  $c$select public.direct_conversation('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (28, 'memberNotifications', 'direct_conversation', 'a1',
  $c$select public.direct_conversation('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c2')$c$,
  'it only finds the conversation these two have'),
 (29, 'memberNotifications', 'send_conversation_message', 'a1',
  $c$select public.send_conversation_message('00000000-0000-4000-8000-0000005470d2', 'An answer')$c$,
  null),
 (30, 'memberNotifications', 'send_conversation_message_v2', 'a1',
  $c$select public.send_conversation_message_v2('00000000-0000-4000-8000-0000005470d2', 'An answer', '00000000-0000-4000-8000-0000005470f1')$c$,
  null),
 (31, 'memberNotifications', 'add_conversation_participant', 'a1',
  $c$select public.add_conversation_participant('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c3')$c$,
  null),
 (32, 'memberNotifications', 'send_member_note', 'a1',
  $c$select public.send_member_note('00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c2', 'A note')$c$,
  null),
 (33, 'memberNotifications', 'forward_message', 'a1',
  $c$select public.forward_message('account_message', '00000000-0000-4000-8000-0000005470d4', 'conversation', '00000000-0000-4000-8000-0000005470d2')$c$,
  null),
 (34, 'memberNotifications', 'leave_conversation', 'a1',
  $c$select public.leave_conversation('00000000-0000-4000-8000-0000005470d2')$c$,
  'it ends a conversation for the one who leaves'),
 (35, 'messageForwarding', 'set_message_forward_lock', 'a1',
  $c$select public.set_message_forward_lock('member_note', '00000000-0000-4000-8000-0000005470d3', true)$c$,
  'it protects what its author wrote'),
 (36, 'memberDataExport', 'submit_rights_request', 'a1',
  $c$select public.submit_rights_request('00000000-0000-4000-8000-0000005470b1', 'access', 'All of it')$c$,
  'it is a legal right');
grant select on door to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-0000005470' || s)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated',
       'authenticated', s || '@refuse-off.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3', 'a4', 'a9']) s;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
 ('00000000-0000-4000-8000-0000005470b1', 'Doors', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-0000005470a1');
-- the owner, somebody appointed to co-own, a plain member, a wall tablet, and a member without an account
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, is_kiosk, status) values
 ('00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a1', true, true, 'none', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c2', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a2', false, true, 'passive', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c3', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a3', false, false, 'none', false, 'active'),
 ('00000000-0000-4000-8000-0000005470c4', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470a4', false, false, 'none', true, 'active');
insert into public.members (id, workspace_id, user_id, status, origin, managed_name, managed_by) values
 ('00000000-0000-4000-8000-0000005470c5', '00000000-0000-4000-8000-0000005470b1', null, 'active', 'delegated', 'Ada OLD', '00000000-0000-4000-8000-0000005470a1');
insert into public.account_badge_pins (user_id, pin_hash, pin_set_at, pin_length)
values ('00000000-0000-4000-8000-0000005470a1', extensions.crypt('483920', extensions.gen_salt('bf', 4)), now(), 6);
insert into public.member_badges (id, workspace_id, member_id, token_hash, label, kind)
values ('00000000-0000-4000-8000-0000005470e1', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', public.badge_token_hash('04ffffffff'), '', 'nfc');
insert into public.conversations (id, workspace_id, kind, title, created_by) values
 ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470b1', 'direct', null, '00000000-0000-4000-8000-0000005470c1'),
 ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470b1', 'group', 'Old group', '00000000-0000-4000-8000-0000005470c1');
insert into public.conversation_participants (conversation_id, member_id, is_admin) values
 ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470c1', false), ('00000000-0000-4000-8000-0000005470d1', '00000000-0000-4000-8000-0000005470c2', false),
 ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c1', true), ('00000000-0000-4000-8000-0000005470d2', '00000000-0000-4000-8000-0000005470c2', true);
insert into public.member_notes (id, workspace_id, from_member_id, to_member_id, body, conversation_id) values
 ('00000000-0000-4000-8000-0000005470d3', '00000000-0000-4000-8000-0000005470b1', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470c2', 'Hello', '00000000-0000-4000-8000-0000005470d1');
insert into public.account_conversations (id, user_a, user_b) values ('00000000-0000-4000-8000-0000005470d5', '00000000-0000-4000-8000-0000005470a1', '00000000-0000-4000-8000-0000005470a2');
insert into public.account_messages (id, conversation_id, author_id, body)
values ('00000000-0000-4000-8000-0000005470d4', '00000000-0000-4000-8000-0000005470d5', '00000000-0000-4000-8000-0000005470a2', 'From outside');

-- Switches [p_feature] on with everything it rests on, or off alone.
create function pg_temp.switch(p_feature text, p_on boolean) returns void language sql as $$
  with recursive up(key) as (
    select p_feature
    union
    select e.parent from up join public.feature_registry_entries e on e.feature_key = up.key where e.parent is not null
  )
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb)
                         || (select jsonb_object_agg(key, true) from up) || jsonb_build_object(p_feature, p_on)
   where id = '00000000-0000-4000-8000-0000005470b1';
$$;

-- What [p_call] answers to the person [p_who]: ok, or the code and the detail. Whatever it did is taken back.
create function pg_temp.answer(p_call text, p_who text) returns text language plpgsql as $$
declare v_code text; v_detail text; v_message text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', '00000000-0000-4000-8000-0000005470' || p_who,
    'role', 'authenticated')::text, true);
  begin
    set local role authenticated;
    execute p_call;
    raise exception 'taken back' using errcode = 'ZZ001';
  exception when others then
    get stacked diagnostics v_code = returned_sqlstate, v_detail = pg_exception_detail, v_message = message_text;
  end;
  if v_code = 'ZZ001' then return 'ok'; end if;
  return v_code || ' ' || case when v_code = 'DKG01' then v_detail else v_message end;
end;
$$;

-- The answer of the row [p_n] with its switch on or off, to the one it is meant for or to [p_who].
create function pg_temp.door_answer(p_n int, p_on boolean, p_who text default null) returns text language plpgsql as $$
declare d door; v_answer text;
begin
  select * into d from door where n = p_n;
  perform pg_temp.switch(d.feature, p_on);
  v_answer := pg_temp.answer(d.call, coalesce(p_who, d.who));
  perform pg_temp.switch(d.feature, true);
  return v_answer;
end;
$$;

select ok(not exists (select 1 from door d
                       where not exists (select 1 from public.feature_registry_entries e where e.feature_key = d.feature)),
  'every switch of the table is a switch');

-- the control: a valid call goes through while the switch is on
select is(pg_temp.door_answer(n, true), 'ok', feature || ' on: ' || name || ' goes through (' || n || ')') from door order by n;

-- switched off
select is(pg_temp.door_answer(n, false),
          case when works is null then 'DKG01 ' || jsonb_build_object('feature', feature)::text else 'ok' end,
          feature || ' off: ' || name || case when works is null then ' refuses' else ' works: ' || works end
            || ' (' || n || ')')
  from door order by n;

-- somebody from outside hears what they heard before, never that the function is off
select ok(pg_temp.door_answer(n, false, 'a9') not like 'ok%' and pg_temp.door_answer(n, false, 'a9') not like 'DKG01%',
          feature || ' off: ' || name || ' says nothing about the switch to somebody from outside (' || n || ')')
  from door where works is null order by n;

-- the one place that decides it
select throws_ok(format('select public.require_feature(%L, %L)', '00000000-0000-4000-8000-0000005470b1', 'noSuchSwitch'), 'XX000', null,
  'an unknown key is a mistake of the caller');
select is(array(select r from unnest(array['anon', 'authenticated']) r
                 where has_function_privilege(r, 'public.require_feature(uuid, text)', 'execute')), '{}'::text[],
  'only functions of the server ask it');
select is(array(select r from unnest(array['anon', 'authenticated']) r
                 where has_function_privilege(r, 'public.managed_access_names_somebody(jsonb)', 'execute')), '{}'::text[],
  'who is named is asked by functions of the server only');

-- the rights of a role are written by the two functions that ask who validates, and by nothing a person can call
select is(array(select r || ' ' || f from unnest(array['anon', 'authenticated']) r,
                       unnest(array['public.set_role_permissions(uuid, text, text[])', 'public.set_role_permission(uuid, text, text, boolean)']) f
                 where has_function_privilege(r, f, 'execute')), '{}'::text[],
  'the rights of a role are written by functions of the server only');

-- a change of the rights that was asked for while the switch was on is still decided, and applied
select pg_temp.switch('roleManagement', false);
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
values ('00000000-0000-4000-8000-0000005470f2', '00000000-0000-4000-8000-0000005470b1', 'matrix_change', 'submitted', '00000000-0000-4000-8000-0000005470c1', '00000000-0000-4000-8000-0000005470c1',
        '{"role": "member", "permission": "manageMembers", "enabled": true, "before": null}', 'pending');
select lives_ok($$update public.events set status = 'confirmed' where id = '00000000-0000-4000-8000-0000005470f2'$$,
  'off: a change that waits can be decided');
select ok((select role_permissions->'member' ? 'manageMembers' from public.workspaces where id = '00000000-0000-4000-8000-0000005470b1'),
  'off: the decided change is applied');
select pg_temp.switch('roleManagement', true);

-- the assistant reads a refusal, not an error
select is(public.mcp_outcome_of('DKG01', 'this function is off in this business'),
  public.mcp_outcome('conflict', '{"reason": "this function is off in this business"}', 'refused'),
  'the assistant is told why');

-- guest visits have no page yet: no level switches them on, a lower one still ends them
update public.workspaces set feature_flags = '{"placeBooking": true, "guestParticipation": false}' where id = '00000000-0000-4000-8000-0000005470b1';
select ok(not (public.setup_levels_plan('00000000-0000-4000-8000-0000005470b1', '{"bookings": "resources"}')->'switch_on' ? 'guestParticipation'),
  'a level does not switch guest visits on');
update public.workspaces
   set feature_flags = (select jsonb_object_agg(feature_key, true) from public.feature_registry_entries) where id = '00000000-0000-4000-8000-0000005470b1';
select ok(public.setup_levels_plan('00000000-0000-4000-8000-0000005470b1', '{"bookings": "simple"}')->'switch_off' ? 'guestParticipation',
  'a lower level switches guest visits off where they are on');

select * from finish();
rollback;
