-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A business has several WhatsApp groups: each person is given those meant for them and learns nothing of the others; older apps see the
-- one marked for them while it is in use and for everybody; an old page does not undo a new link; what people say of a link counts for
-- that link. Rolled back.
begin;
select plan(83);

create or replace function pg_temp.u(n int) returns uuid language sql immutable strict as $f$
  select format('00000000-0000-4000-8000-%s', lpad((569500000 + n)::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.co(n int) returns uuid language sql as $f$ select w.company_id from public.workspaces w where w.id = pg_temp.u(n) $f$;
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
create or replace function pg_temp.refusal(p_sql text) returns text language plpgsql as $f$
begin
  execute p_sql;
  return 'none';
exception when others then
  return sqlstate;
end
$f$;
-- one value of an answer, or the refusal
create or replace function pg_temp.part(p_answer text, p_key text) returns text language sql immutable as $f$
  select case when p_answer like 'ERR%' then p_answer else p_answer::jsonb ->> p_key end $f$;
-- the names a person is given, in their order
create or replace function pg_temp.mine(p_user int, p_assistant boolean default false) returns text language sql as $f$
  select coalesce(string_agg(x.g ->> 'name', ',' order by x.n), '')
    from jsonb_array_elements(pg_temp.run_as(p_user, format('select public.my_whatsapp_groups_v1(%L)::text', pg_temp.u(101)), p_assistant)::jsonb) with ordinality x(g, n)
$f$;
create or replace function pg_temp.open(p_user int, p_group int) returns text language sql as $f$
  select pg_temp.part(pg_temp.run_as(p_user, format('select public.whatsapp_group_open_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_group))), 'link') $f$;
create or replace function pg_temp.save(p_user int, p_req int, p_group int, p_seen text, p_changes text) returns text language sql as $f$
  select pg_temp.part(pg_temp.run_as(p_user, format('select public.whatsapp_group_save_v1(%L, %L, %L, %L, %L)::text',
           pg_temp.u(101), pg_temp.u(p_group), pg_temp.u(p_req), p_seen, p_changes)), 'became_restricted') $f$;
create or replace function pg_temp.old_app() returns text language sql volatile as $f$ select whatsapp_group from public.workspaces where id = pg_temp.u(101) $f$;
create or replace function pg_temp.link(p_group int) returns text language sql volatile as $f$
  select link from public.workspace_whatsapp_groups where id = pg_temp.u(p_group) $f$;
-- the two ways an app of the last release writes the link
create or replace function pg_temp.settings(p_user int, p_settings text, p_opened timestamptz default null) returns text language sql as $f$
  select pg_temp.part(pg_temp.run_as(p_user, format('select public.save_workspace_settings(%L, %L, %L)::text', pg_temp.u(101), p_opened, p_settings)), 'status') $f$;
create or replace function pg_temp.direct(p_user int, p_link text) returns text language sql as $f$
  select coalesce(pg_temp.run_as(p_user, format('update public.workspaces set whatsapp_group = %L where id = %L returning whatsapp_group', p_link, pg_temp.u(101))), '') $f$;
create or replace function pg_temp.mark(p_user int, p_group int, p_mark text, p_on boolean, p_version int default null) returns text language sql as $f$
  select case when a like 'ERR%' then a when (a::jsonb -> p_mark)::boolean then p_mark else '' end
    from pg_temp.run_as(p_user, format('select public.whatsapp_group_mark_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_group), gen_random_uuid(), p_mark, p_on,
           coalesce(p_version, (select link_version from public.workspace_whatsapp_groups where id = pg_temp.u(p_group))))) a $f$;
create or replace function pg_temp.notices() returns text language sql volatile as $f$
  select count(*)::text from public.events where type = 'whatsapp_link_broken' and not (payload ? 'ended') $f$;
create or replace function pg_temp.reads(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select count(*)::text from public.workspaces where id = %L', pg_temp.u(101))) $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wa' || n || '@example.org', '', now(), now(), now()
  from generate_series(1, 13) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'House A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "whatsappIntegration": true, "customRoles": true}'),
  (pg_temp.u(102), 'House B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(10), '{"services": true, "whatsappIntegration": true}');
insert into public.sites (id, workspace_id, name) values (pg_temp.u(731), pg_temp.u(101), 'North'), (pg_temp.u(732), pg_temp.u(102), 'Elsewhere');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, home_site_id)
select pg_temp.u(200 + n), pg_temp.u(case when n = 10 then 102 else 101 end), pg_temp.u(n), n in (1, 10), n in (1, 2, 10),
       case n when 8 then 'pending' when 9 then 'exited' when 13 then 'paused' else 'active' end, '2026-01-01', case when n = 11 then pg_temp.u(731) end
  from unnest(array[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13]) n;
-- a guest is a customer of the business, whose account is no member of it
insert into public.members (id, workspace_id, status, origin) values (pg_temp.u(212), pg_temp.u(101), 'customer', 'guest');
insert into public.workspace_roles (id, workspace_id, key, names) values
  (pg_temp.u(711), pg_temp.u(101), 'helpers', '{"en": "Helpers"}'), (pg_temp.u(712), pg_temp.u(101), 'others', '{"en": "Others"}');
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(711), pg_temp.u(211));
insert into public.service_categories (id, workspace_id, code, label, sort_order) values (pg_temp.u(741), pg_temp.u(101), 'movement', 'Movement', 10);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, category_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'on_site', null),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 12, 'on_site', null),
  (pg_temp.u(303), pg_temp.u(101), 'Dance', 0, 60, 'class', 12, 'on_site', pg_temp.u(741));
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values (pg_temp.u(311), pg_temp.u(101), pg_temp.u(302), 'Pilates in spring', 1);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Room A', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Room B', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(204)), (pg_temp.u(502), pg_temp.u(101), 'Ben', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 302, 303]) s;
insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, occupied, capacity, origin, state)
select pg_temp.u(x.id), pg_temp.u(101), pg_temp.co(101), pg_temp.u(x.service), pg_temp.u(x.teacher), pg_temp.u(x.room),
       case when x.id = 521 then pg_temp.u(311) end, now() + x.at, now() + x.at + interval '1 hour', tstzrange(now() + x.at, now() + x.at + interval '1 hour'), 12, 'single', 'scheduled'
  from (values (520, 301, 501, 401, interval '3 days'), (521, 302, 501, 401, interval '4 days'), (522, 303, 502, 402, interval '3 days'),
               (523, 302, 502, 402, interval '5 days')) x(id, service, teacher, room, at);
insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position)
select s.workspace_id, s.company_id, s.id, s.practitioner_id, 'teacher', 0 from public.sessions s
 where s.workspace_id = pg_temp.u(101) and not exists (select 1 from public.session_leaders l where l.session_id = s.id);
insert into public.session_enrolments (workspace_id, company_id, course_series_id, member_id) values (pg_temp.u(101), pg_temp.co(101), pg_temp.u(311), pg_temp.u(211));
insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, waiting_position, cancelled_at, cancelled_late, cancelled_side) values
  (pg_temp.u(101), pg_temp.co(101), pg_temp.u(520), pg_temp.u(203), 'booked', null, null, null, null),
  (pg_temp.u(101), pg_temp.co(101), pg_temp.u(523), pg_temp.u(207), 'booked', null, null, null, null),
  (pg_temp.u(101), pg_temp.co(101), pg_temp.u(520), pg_temp.u(205), 'cancelled', null, now(), false, 'person'),
  (pg_temp.u(101), pg_temp.co(101), pg_temp.u(520), pg_temp.u(206), 'waiting', 1, null, null, null),
  (pg_temp.u(101), pg_temp.co(101), pg_temp.u(522), pg_temp.u(211), 'booked', null, null, null, null);
insert into public.workspace_whatsapp_groups (id, workspace_id, name, link, audience, base_roles, category_id, service_id, course_series_id, site_id, sort_order, older_apps)
select pg_temp.u(600 + x.n), pg_temp.u(101), x.name, 'https://chat.whatsapp.com/' || x.code, x.audience, x.roles::text[], pg_temp.u(x.cat), pg_temp.u(x.service), pg_temp.u(x.course),
       pg_temp.u(x.site), x.n - 1, x.n = 1
  from (values (1, 'Everyone', 'EveryCode1', 'everybody', '{}', null::int, null::int, null::int, null::int), (2, 'Yoga', 'YogaCode1', 'class', '{}', null, 301, null, null),
               (3, 'Team', 'TeamCode1', 'roles', '{owner,admin}', null, null, null, null), (4, 'Course', 'CourseCode1', 'course', '{}', null, null, 311, null),
               (5, 'Site', 'SiteCode1', 'site', '{}', null, null, null, 731), (6, 'Helpers', 'HelpCode1', 'roles', '{}', null, null, null, null),
               (7, 'Move', 'MoveCode1', 'activity', '{}', 741, null, null, null)) x(n, name, code, audience, roles, cat, service, course, site);
insert into public.workspace_whatsapp_group_roles (workspace_id, group_id, role_id) values (pg_temp.u(101), pg_temp.u(606), pg_temp.u(711));

-- ── what an invitation looks like: the app's field reads the same examples (test/features/workspace/whatsapp_link_examples_test.dart)
select is((select coalesce(string_agg(e ->> 0, ', '), 'none') from jsonb_array_elements($examples$[
  ["the plain invitation","https://chat.whatsapp.com/EveryCode1",true],
  ["the older form of the address","https://chat.whatsapp.com/invite/EveryCode1",true],
  ["a slash at its end","https://chat.whatsapp.com/EveryCode1/",true],
  ["one value after the code","https://chat.whatsapp.com/EveryCode1?mode=ac_t",true],
  ["several values after the code","https://chat.whatsapp.com/EveryCode1?s=cl&p=i&ilr=0",true],
  ["a name nobody has seen yet","https://chat.whatsapp.com/EveryCode1?later-2=a.b%20c",true],
  ["a value that is empty","https://chat.whatsapp.com/EveryCode1?mode=",true],
  ["200 characters after the code","https://chat.whatsapp.com/EveryCode1?x=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",true],
  ["201 characters after the code","https://chat.whatsapp.com/EveryCode1?x=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",false],
  ["nothing","",false],
  ["no code","https://chat.whatsapp.com/",false],
  ["a code that is too short","https://chat.whatsapp.com/abc",false],
  ["a code that is too long","https://chat.whatsapp.com/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",false],
  ["not https","http://chat.whatsapp.com/EveryCode1",false],
  ["no address in front","chat.whatsapp.com/EveryCode1",false],
  ["another host","https://example.org/EveryCode1",false],
  ["the host as the beginning of another","https://chat.whatsapp.com.example.org/EveryCode1",false],
  ["the host as a name before an at sign","https://chat.whatsapp.com@example.org/EveryCode1",false],
  ["the host in other letters","https://CHAT.whatsapp.com/EveryCode1",false],
  ["another path","https://chat.whatsapp.com/EveryCode1/more",false],
  ["a second address in the query","https://chat.whatsapp.com/EveryCode1?u=https://example.org",false],
  ["a name without a value","https://chat.whatsapp.com/EveryCode1?mode",false],
  ["a query with nothing in it","https://chat.whatsapp.com/EveryCode1?",false],
  ["a second question mark","https://chat.whatsapp.com/EveryCode1?a=b?c=d",false],
  ["a fragment","https://chat.whatsapp.com/EveryCode1#top",false],
  ["a fragment after the query","https://chat.whatsapp.com/EveryCode1?mode=ac_t#top",false],
  ["a space at its end","https://chat.whatsapp.com/EveryCode1 ",false],
  ["a space in the query","https://chat.whatsapp.com/EveryCode1?mode=a b",false],
  ["a line break at its end","https://chat.whatsapp.com/EveryCode1\n",false],
  ["a line break and another address","https://chat.whatsapp.com/EveryCode1\nhttps://example.org",false],
  ["a letter outside the plain ones","https://chat.whatsapp.com/EveryCodé1",false]
]$examples$::jsonb) e where public.whatsapp_link_ok(e ->> 1) is distinct from (e ->> 2)::boolean), 'none', 'every example is judged as it says');
-- ── who sees what
select is(pg_temp.mine(7), 'Everyone', 'a group for one class is unknown to everybody else, also to whoever has a place in another class');
select is(pg_temp.mine(3), 'Everyone,Yoga', 'a member with a place in the class sees its group beside the one for everybody');
select is(pg_temp.mine(4), 'Everyone,Yoga,Course', 'the teacher of the class, who also leads the course, sees both');
select is(pg_temp.mine(1), 'Everyone,Team', 'an owner sees what is meant for owners and not the group of a class');
select is(pg_temp.mine(2), 'Everyone,Team', 'an administrator sees what is meant for administrators');
select is(pg_temp.mine(5), 'Everyone', 'a cancelled place opens no group');
select is(pg_temp.mine(6), 'Everyone', 'a place on the waiting list opens no group');
select is(pg_temp.mine(11), 'Everyone,Course,Site,Helpers,Move', 'the enrolment, the home site, a role of the business and the activity each open theirs');
select is(pg_temp.mine(8), '', 'somebody whose membership waits sees none');
select is(pg_temp.mine(9), '', 'somebody who left sees none');
select is(pg_temp.mine(13), '', 'a paused member sees none');
select is((select string_agg(distinct pg_temp.run_as(13, format(x.call, pg_temp.u(101), pg_temp.u(601), pg_temp.u(850))), ' ') from (values
    ('select public.whatsapp_group_open_v1(%1$L, %2$L)::text'), ('select public.whatsapp_group_mark_v1(%1$L, %2$L, %3$L, ''joined'', true)::text'),
    ('select public.whatsapp_group_mark_v1(%1$L, %2$L, %3$L, ''broken'', true, 1)::text')) x(call)), 'ERR DKN01 whatsapp_group_unknown', 'opens none, and says nothing of one');
select is((select string_agg(distinct pg_temp.run_as(13, format(x.call, pg_temp.u(101), pg_temp.u(601), pg_temp.u(850))), ' ') from (values
    ('select public.whatsapp_groups_v1(%1$L)::text'), ('select public.whatsapp_group_save_v1(%1$L, %2$L, %3$L, ''{"name": "Everyone"}'', ''{"name": "Mine"}'')::text'),
    ('select public.whatsapp_groups_order_v1(%1$L, array[%2$L]::uuid[])::text'), ('select public.whatsapp_group_older_apps_v1(%1$L, %2$L)::text'),
    ('select public.whatsapp_group_delete_v1(%1$L, %2$L)::text')) x(call)), 'ERR DKN01 not allowed to manage the WhatsApp groups', 'and manages none');
select is(pg_temp.mine(10), '', 'somebody of another business sees none');
select is(pg_temp.mine(12), '', 'a guest sees none');
select is(pg_temp.mine(3, true), '', 'an assistant is given none');
select is((select string_agg(pg_temp.open(p, g), ' ') from (values (5, 602), (3, 699), (10, 602), (8, 601)) v(p, g)), (select string_agg('ERR DKN01 whatsapp_group_unknown', ' ') from generate_series(1, 4)), 'not meant, unknown and of another business are one refusal');
select is(pg_temp.open(3, 602), 'https://chat.whatsapp.com/YogaCode1', 'the present link of a group one is meant for');
select is(pg_temp.run_as(1, 'select count(*)::text from public.workspace_whatsapp_groups'), 'ERR 42501 permission denied for table workspace_whatsapp_groups', 'nobody reads workspace_whatsapp_groups itself, also not an owner');
select is(pg_temp.run_as(1, 'select count(*)::text from public.workspace_whatsapp_group_marks'), 'ERR 42501 permission denied for table workspace_whatsapp_group_marks', 'nobody reads workspace_whatsapp_group_marks itself, also not an owner');
select is(pg_temp.run_as(3, format('select public.whatsapp_groups_v1(%L)::text', pg_temp.u(101))), 'ERR DKN01 not allowed to manage the WhatsApp groups', 'the list of all groups is for those who manage them');
update public.workspace_role_members set role_id = pg_temp.u(712) where member_id = pg_temp.u(211);
select is(pg_temp.mine(11), 'Everyone,Course,Site,Move', 'a role taken away between two calls closes its group');
update public.sessions set starts_at = now() - interval '2 hours', ends_at = now() - interval '1 hour', occupied = tstzrange(now() - interval '2 hours', now() - interval '1 hour') where id = pg_temp.u(521);
select is(pg_temp.mine(11) || ' ' || pg_temp.mine(4), 'Everyone,Site,Move Everyone,Yoga', 'a course that is over opens no group, also not to who led it');
-- ── the group older apps see
select is(pg_temp.old_app(), 'https://chat.whatsapp.com/EveryCode1', 'the column holds the marked group');
do $do$ begin perform pg_temp.run_as(1, format('select public.whatsapp_groups_order_v1(%L, %L::uuid[])::text', pg_temp.u(101), (select array_agg(g.id order by g.id <> pg_temp.u(602), g.sort_order) from public.workspace_whatsapp_groups g where g.workspace_id = pg_temp.u(101)))); end $do$;
select is((select string_agg(name, ',' order by sort_order) from public.workspace_whatsapp_groups where workspace_id = pg_temp.u(101)) || ' ' || pg_temp.old_app(), 'Yoga,Everyone,Team,Course,Site,Helpers,Move https://chat.whatsapp.com/EveryCode1', 'Yoga moved to the top changes nothing for an older app');
select is(pg_temp.save(1, 801, 601, '{"in_use": true}', '{"in_use": false}') || pg_temp.old_app(), 'false', 'everybody switched off: the column is empty and Yoga does not move up');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode2') || pg_temp.link(601), 'ERR DKX02 whatsapp_group_not_shownhttps://chat.whatsapp.com/EveryCode1', 'a link entered in the old field of a group that is switched off is refused');
select is(pg_temp.save(1, 802, 601, '{"in_use": false}', '{"in_use": true}') || pg_temp.old_app(), 'falsehttps://chat.whatsapp.com/EveryCode1', 'in use again: the column holds it again');
select is(pg_temp.save(1, 803, 601, '{"audience": {"kind": "everybody"}}', '{"audience": {"kind": "roles", "roles": ["member"]}}') || pg_temp.old_app(), 'true', 'restricted: the save says so and the column is empty');
select is(pg_temp.settings(1, '{"address": "2 rue Basse", "whatsapp_group": ""}') || pg_temp.link(601), 'savedhttps://chat.whatsapp.com/EveryCode1', 'the empty value of a page that was shown an empty column changes nothing');
select is(pg_temp.direct(1, '') || pg_temp.link(601), 'https://chat.whatsapp.com/EveryCode1', 'nor does one written into the column');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode2') || ' ' || pg_temp.settings(1, '{"address": "9 rue Haute", "whatsapp_group": "https://chat.whatsapp.com/EveryCode2"}'), 'ERR DKX02 whatsapp_group_not_shown ERR DKX02 whatsapp_group_not_shown', 'a link entered in the old field of a group that is not for everybody is refused, in both old ways');
select is(pg_temp.link(601) || (select ' ' || address from public.workspaces where id = pg_temp.u(101)), 'https://chat.whatsapp.com/EveryCode1 2 rue Basse', 'the group keeps its link, and nothing else of that save is kept');
select is(pg_temp.settings(1, '{"address": "4 rue Basse", "whatsapp_group": "https://chat.whatsapp.com/EveryCode1"}') || pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode1?mode=ac_t') || pg_temp.link(601), 'savedhttps://chat.whatsapp.com/EveryCode1', 'the link the group has is not refused, and stays out of the column');
select is(pg_temp.save(1, 820, 601, '{"link": "https://chat.whatsapp.com/EveryCode1"}', '{"link": "https://chat.whatsapp.com/EveryCode2"}') || pg_temp.settings(1, '{"address": "5 rue Basse", "whatsapp_group": "https://chat.whatsapp.com/EveryCode1"}') || pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode1') || pg_temp.link(601), 'falsesavedhttps://chat.whatsapp.com/EveryCode2', 'nor is the link that was replaced: an old page saves its other settings');
select is(pg_temp.direct(3, 'https://chat.whatsapp.com/Other0001') || pg_temp.link(601), 'https://chat.whatsapp.com/EveryCode2', 'somebody without the right changes nothing');
select is(pg_temp.save(1, 804, 601, '{"audience": {"kind": "roles", "roles": ["member"]}}', '{"audience": {"kind": "everybody"}}') || pg_temp.old_app(), 'falsehttps://chat.whatsapp.com/EveryCode2', 'open again: the column holds the present link');
-- ── an old page beside a new link
select is(pg_temp.save(1, 805, 601, '{"link": "https://chat.whatsapp.com/EveryCode2"}', '{"link": "https://chat.whatsapp.com/EveryCode3?mode=ac_t"}') || pg_temp.old_app(), 'falsehttps://chat.whatsapp.com/EveryCode3?mode=ac_t', 'the link is replaced');
select is(pg_temp.settings(1, '{"address": "3 rue Haute", "whatsapp_group": "https://chat.whatsapp.com/EveryCode2"}') || pg_temp.old_app(), 'savedhttps://chat.whatsapp.com/EveryCode3?mode=ac_t', 'the settings save of an old page keeps the new link');
select is((select address from public.workspaces where id = pg_temp.u(101)), '3 rue Haute', 'and saves the other setting');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode2'), 'https://chat.whatsapp.com/EveryCode3?mode=ac_t', 'so does a direct write of the column');
select is(pg_temp.settings(1, '{"whatsapp_group": "https://chat.whatsapp.com/EveryCode2"}', '2020-01-01'), 'ERR DK409 the workspace settings changed since they were opened', 'a page that says when it was opened is told that the settings changed');
select is(pg_temp.settings(1, '{"whatsapp_group": "https://chat.whatsapp.com/EveryCode2"}', (select modified_datetime from public.workspaces where id = pg_temp.u(101))) || pg_temp.old_app(), 'savedhttps://chat.whatsapp.com/EveryCode2', 'a page as fresh as the row may go back to an earlier link');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode4'), 'https://chat.whatsapp.com/EveryCode4', 'an older app replaces the link');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/') || ' ' || pg_temp.settings(1, '{"whatsapp_group": "https://chat.whatsapp.com/EveryCode5/more"}'), 'ERR DKX02 whatsapp_link_malformed ERR DKX02 whatsapp_link_malformed', 'both old ways ask for a whole invitation');
select is(pg_temp.direct(1, '') || pg_temp.link(601) || pg_temp.mine(5), '', 'an older app empties it, and a group without a link is shown to nobody');
select is(pg_temp.save(1, 821, 601, '{"in_use": true}', '{"in_use": false}') || pg_temp.settings(1, '{"address": "6 rue Basse", "whatsapp_group": "https://chat.whatsapp.com/EveryCode4"}') || pg_temp.link(601) || pg_temp.save(1, 822, 601, '{"in_use": false}', '{"in_use": true}'), 'falsesavedfalse', 'a page from before does not enter it again while the group is switched off');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode4'), 'https://chat.whatsapp.com/EveryCode4', 'and enters it again');
-- ── what people say of a link
select is(pg_temp.mark(3, 601, 'joined', true) || pg_temp.mark(3, 601, 'joined', false), 'joined', 'that one is in the group is said and taken back');
select is(pg_temp.mark(5, 602, 'joined', true), 'ERR DKN01 whatsapp_group_unknown', 'not for a group one is not meant for');
select is(pg_temp.mark(3, 601, 'broken', true) || pg_temp.mark(3, 601, 'broken', true) || pg_temp.mark(4, 601, 'broken', true) || pg_temp.notices(), 'brokenbrokenbroken0', 'two people, one of them twice: nobody is told yet');
select is(pg_temp.mark(5, 601, 'broken', true) || pg_temp.mark(6, 601, 'broken', true) || pg_temp.mark(2, 601, 'broken', true) || pg_temp.notices(), 'brokenbrokenbroken1', 'the third person makes one notice, and more people make no second one');
select is((select payload::text like '%whatsapp.com%' from public.events where type = 'whatsapp_link_broken'), false, 'the notice holds no link');
do $do$ begin perform set_config('t.old', (select link_version::text from public.workspace_whatsapp_groups where id = pg_temp.u(601)), true); end $do$;
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode5') || pg_temp.notices(), 'https://chat.whatsapp.com/EveryCode50', 'a new link ends the notice');
select is(pg_temp.mark(3, 601, 'broken', true, current_setting('t.old')::int) || pg_temp.mark(4, 601, 'broken', true, current_setting('t.old')::int) || pg_temp.mark(2, 601, 'broken', true, current_setting('t.old')::int) || pg_temp.notices(), '0', 'late reports about the old link do not touch the new one');
select is(pg_temp.mark(2, 601, 'broken', true) || pg_temp.notices(), 'broken1', 'one administrator is enough');
-- ── managing
select is(pg_temp.save(1, 806, 602, '{"name": "Yog"}', '{"name": "Yoga evening"}') like 'ERR DK409%changed_meanwhile%', true, 'a value that is another one by now is not overwritten');
select is(pg_temp.save(1, 807, 602, '{"name": "Yoga"}', '{"name": "Yoga at night"}') || pg_temp.save(1, 807, 602, '{"name": "Yoga"}', '{"name": "Yoga at night"}'), 'falsefalse', 'the same request has one effect');
select is(pg_temp.save(1, 808, 602, '{"link": "https://chat.whatsapp.com/YogaCode1"}', '{"link": "https://example.org/x"}'), 'ERR DKX02 whatsapp_link_malformed', 'a link that is no invitation is refused');
select is(pg_temp.save(1, 809, 602, jsonb_build_object('audience', jsonb_build_object('kind', 'class', 'id', pg_temp.u(301)))::text, jsonb_build_object('audience', jsonb_build_object('kind', 'site', 'id', pg_temp.u(732)))::text), 'ERR DKX02 audience_unknown', 'a site of another business is refused');
select is(pg_temp.save(3, 810, 602, '{"name": "Yoga at night"}', '{"name": "Mine"}'), 'ERR DKN01 not allowed to manage the WhatsApp groups', 'a member does not change a group');
select is(pg_temp.run_as(1, format('select public.whatsapp_group_save_v1(%L, null, %L, ''{}'', %L) ->> ''became_restricted''', pg_temp.u(101), pg_temp.u(811), '{"name": "Late", "link": "https://chat.whatsapp.com/LateCode1"}')) || pg_temp.mine(5), 'falseEveryone,Late', 'a new group is for everybody, and comes last');
select is(pg_temp.old_app(), 'https://chat.whatsapp.com/EveryCode5', 'a new group is not the one older apps see');
select is(pg_temp.run_as(1, format('select public.whatsapp_group_older_apps_v1(%L, %L)::text', pg_temp.u(101), (select id from public.workspace_whatsapp_groups where name = 'Late'))) || pg_temp.old_app(), 'https://chat.whatsapp.com/LateCode1', 'the command of its own chooses another group for older apps');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/EveryCode5') || pg_temp.link(601), 'https://chat.whatsapp.com/LateCode1https://chat.whatsapp.com/EveryCode5', 'a page that still shows the group before it does not put its link into the other one');
-- ── what travels, a person, the end
select is(pg_temp.run_as(1, format('select public.export_workspace_configuration(%L)::text', pg_temp.u(101))) like '{%whatsapp.com%', false, 'no link travels with a configuration');
do $do$ begin perform pg_temp.run_as(1, format('select public.import_workspace_configuration(%L, %L::jsonb)::text', pg_temp.u(101), '{"workspace": {"whatsapp_group": "https://chat.whatsapp.com/Foreign01"}}')); end $do$;
select is(pg_temp.old_app(), 'https://chat.whatsapp.com/LateCode1', 'and none comes in with an older one');
select is(pg_temp.refusal(format('select public.template_wording_check(%L, %L)', pg_temp.u(101), '{"workspace": {"invitation_templates": {"en": "Join https://chat.whatsapp.com/YogaCode1 now"}}}')), 'P0001', 'the check of the invitation texts knows the link of every group');
select is(pg_temp.refusal(format('select public.configuration_text_check(%L, %L)', pg_temp.u(101), '{"template": {"description": "Join https://chat.whatsapp.com/YogaCode1 now"}}')), 'DKG11', 'so does the check of a shared configuration');
select is((select count(*)::int from public.personal_export_tables where table_name = 'workspace_whatsapp_group_marks'), 1, 'the marks stand in the export a person makes of their own data');
select is((select jsonb_agg(m -> 'member_id' order by m ->> 'group_id')::text || (x.a like '%whatsapp.com%')::text from pg_temp.run_as(3, format('select (public.export_my_data(%L) -> ''whatsapp_group_marks'')::text', pg_temp.u(101))) x(a), jsonb_array_elements(x.a::jsonb) m group by x.a),
  format('["%s"]false', pg_temp.u(203)), 'the export of a person holds their own marks, nobody else''s, and no link');
do $do$ begin perform public.member_records_erase(pg_temp.u(101), pg_temp.u(203)); end $do$;
select is(pg_temp.run_as(3, format('select (public.export_my_data(%L) -> ''whatsapp_group_marks'')::text', pg_temp.u(101))), '[]', 'after the erasure their export holds none');
select is((select jsonb_agg(distinct m -> 'member_id')::text from jsonb_array_elements(pg_temp.run_as(4, format('select (public.export_my_data(%L) -> ''whatsapp_group_marks'')::text', pg_temp.u(101)))::jsonb) m), format('["%s"]', pg_temp.u(204)), 'and that of another person still holds theirs');
select is((select count(*)::int from public.workspace_whatsapp_group_marks where member_id = pg_temp.u(203)), 0, 'and go when the person is erased');
select is(pg_temp.run_as(1, format('select public.whatsapp_group_delete_v1(%L, %L)::text', pg_temp.u(101), (select id from public.workspace_whatsapp_groups where name = 'Late'))) || pg_temp.old_app(), '', 'deleted: the column is empty and no other group moves up');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/LateCode1'), '', 'an old page does not bring a deleted group back');
select is(pg_temp.direct(1, 'https://chat.whatsapp.com/Fresh0001'), 'https://chat.whatsapp.com/Fresh0001', 'a new link of an older app makes the marked group anew');
select is((select name from public.workspace_whatsapp_groups where workspace_id = pg_temp.u(101) and older_apps), 'House A', 'under the name of the business');
select is((select string_agg(p || ':' || pg_temp.reads(p), ' ' order by p) from unnest(array[3, 9, 10, 12]) p), '3:1 9:0 10:0 12:0', 'the row of the business, read directly by a member, somebody who left, of another business and a guest');
update public.workspaces set feature_flags = feature_flags || '{"whatsappIntegration": false}' where id = pg_temp.u(101);
select is(pg_temp.mine(4) || pg_temp.open(4, 602), 'ERR DKN01 whatsapp_group_unknown', 'with the function off nobody is given a group');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, whatsapp_group) values
  (pg_temp.u(103), 'House C', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'https://chat.whatsapp.com/HouseC001');
select is((select older_apps and audience = 'everybody' from public.workspace_whatsapp_groups where workspace_id = pg_temp.u(103)), true, 'a business created with a link has its marked group');
delete from public.workspaces where id = pg_temp.u(103);
select is((select count(*)::int from public.workspace_whatsapp_groups where workspace_id = pg_temp.u(103)), 0, 'and takes it along when it is deleted');

select * from finish();
rollback;
