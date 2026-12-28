-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A conversation goes on in a WhatsApp group for those the group is meant for, and whoever manages the groups finds who is to be taken
-- out of one: at once where a role or the membership ended, after 14 days where a class did. Rolled back.
begin;
select plan(49);

create or replace function pg_temp.u(n int) returns uuid language sql immutable strict as $f$
  select format('00000000-0000-4000-8000-%s', lpad((569590000 + n)::text, 12, '0'))::uuid
$f$;
-- runs one statement as an account and answers its value, or the refusal with its detail (its sentence where there is none)
create or replace function pg_temp.run_as(p_user int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_assistant then jsonb_build_object('client_id', 'assistant') else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.talk(p_user int) returns jsonb language sql as $f$
  select pg_temp.run_as(p_user, format('select public.conversation_whatsapp_group_v1(%L)::text', pg_temp.u(801)))::jsonb $f$;
-- the name on the button of a person, or nothing
create or replace function pg_temp.button(p_user int) returns text language sql as $f$ select coalesce(pg_temp.talk(p_user) #>> '{group,name}', '') $f$;
create or replace function pg_temp.tie(p_user int, p_group int, p_seen int, p_assistant boolean default false) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.conversation_whatsapp_group_set_v1(%L, %L, %L)::text', pg_temp.u(801), pg_temp.u(p_group), pg_temp.u(p_seen)), p_assistant) $f$;
create or replace function pg_temp.entries(p_user int, p_assistant boolean default false) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.whatsapp_groups_take_out_v1(%L)::text', pg_temp.u(101)), p_assistant) $f$;
-- the entries as member:group:place, in their order
create or replace function pg_temp.out() returns text language sql as $f$
  select coalesce(string_agg(right(e ->> 'member_id', 3) || ':' || (e ->> 'group') || ':' || coalesce(e ->> 'place', case when (e ->> 'left')::boolean then 'left' else '' end), ',' order by e ->> 'member_id', e ->> 'group'), '')
    from jsonb_array_elements(pg_temp.entries(1)::jsonb) e $f$;
create or replace function pg_temp.done(p_user int, p_member int, p_group int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.whatsapp_group_taken_out_v1(%L, %L)::text', pg_temp.u(101),
    (select k.id from public.workspace_whatsapp_group_marks k where k.member_id = pg_temp.u(p_member) and k.group_id = pg_temp.u(p_group)))) $f$;
create or replace function pg_temp.joined(p_user int, p_group int, p_on boolean) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.whatsapp_group_mark_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_group), gen_random_uuid(), 'joined', p_on)) $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wc' || n || '@example.org', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'House A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "whatsappIntegration": true, "customRoles": true}');
-- 1 the owner, 2 an administrator, 3 of the yoga class, 4 the teacher, 5 a member, 6 a member outside the conversation
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 2), 'active', '2026-01-01' from generate_series(1, 6) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Room A', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(204));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
select pg_temp.u(520), w.id, w.company_id, pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), now() + interval '3 days', now() + interval '3 days 1 hour',
       tstzrange(now() + interval '3 days', now() + interval '3 days 1 hour'), 12, 'single', 'scheduled' from public.workspaces w where w.id = pg_temp.u(101);
insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position)
select s.workspace_id, s.company_id, s.id, s.practitioner_id, 'teacher', 0 from public.sessions s
 where s.id = pg_temp.u(520) and not exists (select 1 from public.session_leaders l where l.session_id = s.id);
insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state)
select s.workspace_id, s.company_id, s.id, pg_temp.u(203), 'booked' from public.sessions s where s.id = pg_temp.u(520);
insert into public.workspace_whatsapp_groups (id, workspace_id, name, link, audience, base_roles, service_id, sort_order) values
  (pg_temp.u(601), pg_temp.u(101), 'Everyone', 'https://chat.whatsapp.com/EveryoneAAAA', 'everybody', '{}', null, 0),
  (pg_temp.u(602), pg_temp.u(101), 'Yogis', 'https://chat.whatsapp.com/YogisBBBB', 'class', '{}', pg_temp.u(301), 1),
  (pg_temp.u(603), pg_temp.u(101), 'Team', 'https://chat.whatsapp.com/TeamCCCC', 'roles', '{admin}', null, 2);
insert into public.conversations (id, workspace_id, kind, title, created_by) values (pg_temp.u(801), pg_temp.u(101), 'group', 'Mats', pg_temp.u(203));
insert into public.conversation_participants (conversation_id, member_id, is_admin)
select pg_temp.u(801), pg_temp.u(200 + n), n in (1, 3, 5) from generate_series(1, 5) n;

-- ── a conversation and its group
select is(pg_temp.talk(3) -> 'choices', jsonb_build_array(jsonb_build_object('id', pg_temp.u(601), 'name', 'Everyone'), jsonb_build_object('id', pg_temp.u(602), 'name', 'Yogis')),
  'who administers the conversation chooses among the groups they are given');
select is(jsonb_array_length(pg_temp.talk(1) -> 'choices'), 3, 'who also manages the groups chooses among all of them');
select is(pg_temp.talk(2) ->> 'may_tie', 'false', 'who does not administer the conversation chooses nothing');
select is(pg_temp.tie(2, 601, null), 'ERR DKN01 whatsapp_group_unknown', 'and is refused');
select is(pg_temp.tie(3, 603, null), 'ERR DKN01 whatsapp_group_unknown', 'a group that is not given to its administrator is refused as one that does not exist');
select is(pg_temp.tie(6, 601, null), 'ERR DKN01 whatsapp_group_unknown', 'somebody outside the conversation is refused with the same words');
select ok(pg_temp.tie(3, 602, null, true) like 'ERR%', 'an assistant is refused');
select is(pg_temp.tie(3, 602, null), '', 'the administrator ties the conversation to the group of the class');
select is(pg_temp.button(3), 'Yogis', 'who has a place in the class goes on there');
select is(pg_temp.button(4), 'Yogis', 'and who teaches it');
select is(pg_temp.button(2), '', 'somebody else of the conversation sees nothing');
select is(pg_temp.talk(2), pg_temp.talk(6), 'the answer is the one of a conversation without a group');
select is(pg_temp.talk(5) - 'choices', pg_temp.talk(2) - 'choices', 'an administrator the group is not meant for learns of no tie');
select is(pg_temp.tie(5, 601, null), 'ERR DKN01 whatsapp_group_unknown', 'and cannot tie over it');
select is(pg_temp.talk(1) #>> '{tied,name}', 'Yogis', 'who manages the groups sees the tie without being of the class');
select is(pg_temp.button(1), '', 'and has no button, because the group is not for them');
select ok(pg_temp.talk(3)::text not like '%chat.whatsapp%', 'no answer about the tie holds a link');
select ok(pg_temp.run_as(3, 'select count(*)::text from public.conversation_whatsapp_groups') like 'ERR 42501%', 'the table answers nobody directly');
select is(pg_temp.tie(1, 601, 601), 'ERR DK409 {"reason": "changed_meanwhile"}', 'a page that shows an older tie does not overwrite the present one');
update public.workspace_whatsapp_groups set in_use = false where id = pg_temp.u(602);
select is(pg_temp.button(3), '', 'a group that is switched off ends the button');
select is(pg_temp.talk(1) #>> '{tied,in_use}', 'false', 'and who manages the groups sees that it is off');
update public.workspace_whatsapp_groups set in_use = true where id = pg_temp.u(602);
select is(pg_temp.tie(1, 601, 602), '', 'another group is chosen');
select is(pg_temp.button(2), 'Everyone', 'a group for everybody stands for each of the conversation');
select is(pg_temp.tie(1, null, 601), '', 'the tie is taken away');
select is(pg_temp.button(2), '', 'and the button with it');
select is(pg_temp.tie(1, 603, null), '', 'tied to the group of the team');
delete from public.workspace_whatsapp_groups where id = pg_temp.u(603);
select is((select count(*)::int from public.conversation_whatsapp_groups), 0, 'the tie ends with a deleted group');
insert into public.workspace_whatsapp_groups (id, workspace_id, name, link, audience, base_roles, sort_order) values
  (pg_temp.u(603), pg_temp.u(101), 'Team', 'https://chat.whatsapp.com/TeamCCCC', 'roles', '{admin}', 2);

-- ── for whom a group is
select is((select jsonb_agg(g -> 'for') from jsonb_array_elements(pg_temp.run_as(3, format('select public.my_whatsapp_groups_v1(%L)::text', pg_temp.u(101)))::jsonb) g),
  jsonb_build_array(null, jsonb_build_object('kind', 'class', 'id', pg_temp.u(301))), 'a person is told which class a group is for');
select is((select g -> 'for' from jsonb_array_elements(pg_temp.run_as(2, format('select public.my_whatsapp_groups_v1(%L)::text', pg_temp.u(101)))::jsonb) g where g ->> 'name' = 'Team'),
  'null'::jsonb, 'and of a group for roles nothing about them');

-- ── who is to be taken out
select ok(pg_temp.joined(2, 603, true) not like 'ERR%' and pg_temp.joined(3, 602, true) not like 'ERR%' and pg_temp.joined(5, 601, true) not like 'ERR%', 'three people say that they are in a group');
select is(pg_temp.out(), '', 'while each is meant for theirs nobody is to be taken out');
update public.members set is_admin = false where id = pg_temp.u(202);
select is(pg_temp.out(), '202:Team:', 'who loses the role stands there at once');
update public.members set is_admin = true where id = pg_temp.u(202);
select is(pg_temp.out(), '', 'and no longer once it is given back');
update public.members set status = 'paused' where id = pg_temp.u(205);
select is(pg_temp.out(), '', 'a paused membership has not ended');
update public.members set status = 'exited' where id = pg_temp.u(205);
select is(pg_temp.out(), '205:Everyone:left', 'who leaves the business stands there at once');
select ok(pg_temp.entries(1) not like '%chat.whatsapp%', 'no link stands in an entry');
select ok(pg_temp.entries(3) like 'ERR DKN01%' and pg_temp.entries(1, true) like 'ERR%', 'a member and an assistant are refused');
update public.workspace_whatsapp_group_marks set left_at = now() - interval '90 days' where member_id = pg_temp.u(205);
select is(pg_temp.out(), '', 'after 90 days the entry ends');
select is(public.whatsapp_group_marks_purge(), 1, 'and what was kept for it is deleted');

-- the class between two bookings; the rows are moved in time, so nothing else may move with them
set local session_replication_role = replica;
create or replace function pg_temp.class_ended(p_days int) returns void language sql as $f$
  update public.sessions set starts_at = now() - make_interval(days => p_days, hours => 1), ends_at = now() - make_interval(days => p_days),
    occupied = tstzrange(now() - make_interval(days => p_days, hours => 1), now() - make_interval(days => p_days)) where id = pg_temp.u(520) $f$;
update public.sessions set created_datetime = now() - interval '40 days', modified_datetime = now() - interval '40 days' where id = pg_temp.u(520);
update public.session_bookings set created_datetime = now() - interval '40 days', modified_datetime = now() - interval '40 days' where session_id = pg_temp.u(520);
select pg_temp.class_ended(13);
select is(pg_temp.button(3) || pg_temp.out(), '', 'between two bookings, 13 days after the last date, nobody is to be taken out');
select pg_temp.class_ended(14);
select is(pg_temp.out(), '203:Yogis:Yoga', 'after 14 days the entry comes, with the class');
update public.session_bookings set state = 'cancelled', cancelled_at = now(), cancelled_late = false, cancelled_side = 'person', modified_datetime = now() - interval '1 day' where session_id = pg_temp.u(520);
update public.sessions set starts_at = now() + interval '1 day', ends_at = now() + interval '25 hours', occupied = tstzrange(now() + interval '1 day', now() + interval '25 hours') where id = pg_temp.u(520);
select is(pg_temp.out(), '', 'a place given up yesterday counts from yesterday');
update public.session_bookings set modified_datetime = now() - interval '14 days' where session_id = pg_temp.u(520);
select is(pg_temp.out(), '203:Yogis:Yoga', 'and for 14 days');
update public.workspace_whatsapp_groups set value_changes = jsonb_build_object('audience', jsonb_build_object('at', now() - interval '2 days')) where id = pg_temp.u(602);
select is(pg_temp.out(), '', 'a group that was given to this class two days ago waits its 14 days');
update public.workspace_whatsapp_groups set value_changes = '{}' where id = pg_temp.u(602);
set local session_replication_role = origin;

select ok(pg_temp.done(3, 203, 602) like 'ERR DKN01%', 'a member cannot say that it is done');
select is(pg_temp.done(1, 203, 602), '', 'who manages the groups says that it is done');
select is(pg_temp.out(), '', 'and the entry is gone');
select is(pg_temp.done(1, 203, 602), '', 'said twice it changes nothing');
select ok(pg_temp.done(1, 202, 603) = '' and (select joined_at is not null from public.workspace_whatsapp_group_marks where member_id = pg_temp.u(202)),
  'what somebody meant for the group said stays theirs');

select * from finish();
rollback;
