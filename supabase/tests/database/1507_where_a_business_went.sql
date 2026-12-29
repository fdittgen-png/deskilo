-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Where a business is that this server has let go: its members read it and are told once, a stranger learns nothing, and what strangers
-- could read of it is closed until it is handed back. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8507-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor: its answer, or ERR and the code
create or replace function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name
$f$;
create temp table keep (name text primary key, v text);
create or replace function pg_temp.kept(p_name text) returns text language sql stable as $f$ select v from pg_temp.keep where name = p_name $f$;
-- what person n reads of where a business is
create or replace function pg_temp.moved(n int, p_shop uuid) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_moved_v1(%L)::text', p_shop))
$f$;
-- the pushes that say a business has moved
create or replace function pg_temp.pushes() returns int language sql as $f$
  select count(*)::int from net.http_request_queue q where convert_from(q.body, 'UTF8')::jsonb ? 'departure_id'
$f$;

-- person 1 runs the server, 2 owns Left shop, 3 owns Stays shop, 4 is a member of Left shop, 5 is paused, 6 waits, 7 has left
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'where-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 7) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Left shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''Stays shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  insert into public.members (workspace_id, user_id, status)
  select pg_temp.shop('Left shop'), pg_temp.u(x.n), x.status from (values (4, 'active'), (5, 'paused'), (6, 'pending'), (7, 'exited')) x(n, status);
end $$;
set local session_replication_role = replica;
delete from public.push_config;
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://old.example/functions/v1', 'anon');
update public.workspaces set feature_flags = feature_flags || '{"publicListings": true, "placeBooking": true, "spaceInquiries": true}'::jsonb,
       visibility = 'public', visibility_set_at = now()
 where id in (pg_temp.shop('Left shop'), pg_temp.shop('Stays shop'));
insert into public.public_workspace_cards (workspace_id, company_id, name, search_text, document)
select w.id, w.company_id, w.name, w.name, '{}' from public.workspaces w where w.id in (pg_temp.shop('Left shop'), pg_temp.shop('Stays shop'))
on conflict (workspace_id) do nothing;
insert into public.reservations (workspace_id, company_id, member_id, starts_at, ends_at, space_label)
select m.workspace_id, m.company_id, m.id, now() + interval '1 day', now() + interval '25 hours', 'Desk 1' from public.members m
 where m.workspace_id = pg_temp.shop('Left shop') and m.user_id = pg_temp.u(4);
insert into public.me_calendar_feeds (user_id, token_hash, detail, busy_label)
values (pg_temp.u(4), encode(extensions.digest(repeat('a', 64), 'sha256'), 'hex'), 'full', 'Busy');
set local session_replication_role = origin;

-- what a stranger sees of a shop: its card, whether its free places are answered, and its dates in the feed of person 4
create or replace function pg_temp.outside(p_shop uuid) returns text language sql as $f$
  select concat_ws(' ',
    case when exists (select 1 from public.public_workspace_listing() l where l.workspace_id = p_shop) then 'card' end,
    case when public.public_availability_read(p_shop, now() + interval '1 day', now() + interval '26 hours', 'desk', 1) ->> 'time_zone' = 'Europe/Paris'
         then 'places' end,
    case when exists (select 1 from jsonb_array_elements(public.me_calendar_feed_read_v1(repeat('a', 64)) -> 'items') i
                       where i ->> 'business' = (select w.name from public.workspaces w where w.id = p_shop)) then 'dates' end)
$f$;
select is(pg_temp.outside(pg_temp.shop('Left shop')), 'card places dates', 'before the move the card, the free places and the dates are there');
select is(pg_temp.moved(4, pg_temp.shop('Left shop')), '{"moved": false}', 'a business that is here has not moved');

-- the move up to the last copy
insert into keep values ('pass', pg_temp.as_user(1, 'select public.operator_move_pass_v1() ->> ''pass'''));
select is(pg_temp.as_user(2, format('select public.business_move_agree_v1(%L, %L) ->> ''address''', pg_temp.shop('Left shop'),
  jsonb_build_object('format', 1, 'place', pg_temp.u(70), 'business', pg_temp.shop('Left shop'), 'server', pg_temp.u(80), 'address', 'https://new.example',
    'key', 'publishable', 'name', 'New house', 'country', 'DE', 'hand_back', public.business_move_print('the way back')))),
  'https://new.example', 'the owner agrees to the new server');
select is(pg_temp.as_user(1, format('select public.operator_rest_business_v1(%L, ''moving_away'') ->> ''reason''', pg_temp.shop('Left shop'))),
  'moving_away', 'the business rests');
update public.businesses_at_rest set rested_at = now() - interval '121 minutes';
insert into keep values ('print', public.business_move_last_copy(pg_temp.kept('pass'), pg_temp.shop('Left shop'), pg_temp.u(70)) ->> 'release');
select is(public.business_move_copied(pg_temp.shop('Left shop'), pg_temp.u(70), pg_temp.kept('print'), repeat('a', 64), 12, 3) ->> 'copied', 'true', 'the last copy is whole');
select is(pg_temp.moved(4, pg_temp.shop('Left shop')), '{"moved": false}', 'at rest and not let go, it has not moved');
select is(pg_temp.outside(pg_temp.shop('Left shop')), 'card places dates', 'and all of it is still read from outside');
select is(pg_temp.pushes(), 0, 'nobody was told yet');

-- the table of the cards itself, read by somebody without a sign-in and by a stranger who is signed in
create or replace function pg_temp.cards(p_role text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', case p_role when 'anon' then '{"role": "anon"}'
    else jsonb_build_object('sub', pg_temp.u(3), 'role', 'authenticated')::text end, true);
  execute format('set local role %I', p_role);
  select string_agg(c.name, ', ' order by c.name) into v from public.public_workspace_cards c where c.name in ('Left shop', 'Stays shop');
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
select is(pg_temp.cards('anon'), 'Left shop, Stays shop', 'the table of the cards shows both without a sign-in');
-- a stranger asks to join by the card, and asks its hosts
create or replace function pg_temp.knocks() returns text language sql as $f$
  select pg_temp.as_user(3, format('select public.request_public_workspace_profile(%L)::text', pg_temp.shop('Left shop')))
$f$;

-- let go
create or replace function pg_temp.go() returns text language sql as $f$
  select public.business_move_let_go(pg_temp.kept('pass'), jsonb_build_object('format', 1, 'business', pg_temp.shop('Left shop'), 'place', pg_temp.u(70),
    'server', pg_temp.u(80), 'copy', repeat('a', 64), 'release', pg_temp.kept('print'), 'rows', 12, 'files', 3)) ->> 'again'
$f$;
select is(pg_temp.go(), 'false', 'this server lets go');
select is(pg_temp.pushes(), 1, 'one push is handed over');
select is(pg_temp.go(), 'true', 'asked again it says the same');
select is(pg_temp.pushes(), 1, 'and hands over no second push');

select is(pg_temp.moved(4, pg_temp.shop('Left shop'))::jsonb - 'moved_at',
  jsonb_build_object('moved', true, 'name', 'New house', 'address', 'https://new.example', 'country', 'DE', 'key', 'publishable', 'server', pg_temp.u(80)),
  'a member reads where it is, and nothing more: no release, no code, no fingerprint');
select is((pg_temp.moved(4, pg_temp.shop('Left shop'))::jsonb ->> 'moved_at')::timestamptz,
  (select d.released_at from public.business_departures d where d.place_id = pg_temp.u(70)), 'and since when');
select is(pg_temp.moved(5, pg_temp.shop('Left shop')), pg_temp.moved(4, pg_temp.shop('Left shop')), 'a paused member reads the same');
select is(pg_temp.moved(6, pg_temp.shop('Left shop')), pg_temp.moved(4, pg_temp.shop('Left shop')), 'and so does one who still waits');
select is(pg_temp.moved(2, pg_temp.shop('Left shop')), pg_temp.moved(4, pg_temp.shop('Left shop')), 'and the owner');
select is(pg_temp.moved(7, pg_temp.shop('Left shop')), 'ERR DKN01', 'who has left reads nothing');
select is(pg_temp.moved(3, pg_temp.shop('Left shop')), 'ERR DKN01', 'a stranger learns nothing');
select is(pg_temp.moved(3, pg_temp.u(99)), 'ERR DKN01', 'and gets the same answer for a number nobody has');
select is(has_function_privilege('anon', 'public.business_moved_v1(uuid)', 'execute'), false, 'without a sign-in nobody asks');
select is(pg_temp.outside(pg_temp.shop('Left shop')), '', 'from outside nothing of it is read any more');
select is(pg_temp.cards('anon'), 'Stays shop', 'nor in the table of the cards, without a sign-in');
select is(pg_temp.cards('authenticated'), 'Stays shop', 'or with one');
select is(pg_temp.knocks(), 'ERR P0001', 'whoever asks to join by the card is told that there is none, not that the business rests');
select is((select count(*)::int from public.public_workspace_cards c where c.workspace_id = pg_temp.shop('Left shop')), 1, 'the row of its card is untouched');
select is(pg_temp.outside(pg_temp.shop('Stays shop')), 'card places', 'another business is read as before');

-- whom the push function tells
create or replace function pg_temp.told() returns jsonb language sql as $f$
  select public.business_moved_recipients_v1((select d.id from public.business_departures d where d.place_id = pg_temp.u(70)))
$f$;
select is(has_function_privilege('authenticated', 'public.business_moved_recipients_v1(uuid)', 'execute'), false, 'no person asks for the recipients');
select is((select jsonb_agg(m.user_id order by m.user_id) from public.members m where to_jsonb(m.id) <@ (select v -> 'members' from (select pg_temp.told() v) t)),
  jsonb_build_array(pg_temp.u(2), pg_temp.u(4), pg_temp.u(5), pg_temp.u(6)), 'every member who has not left is told');
select is(pg_temp.told(), null, 'once');

-- handed back
select is(public.business_move_wake(pg_temp.kept('pass'), pg_temp.shop('Left shop'), pg_temp.u(70), 'the way back') ->> 'again', 'false', 'the business goes on here');
select is(pg_temp.moved(4, pg_temp.shop('Left shop')), '{"moved": false}', 'it is here again');
select is(pg_temp.outside(pg_temp.shop('Left shop')), 'card places dates', 'and is read from outside again');
select is(pg_temp.cards('anon'), 'Left shop, Stays shop', 'the table of the cards shows it again');
select is(pg_temp.pushes(), 1, 'no second message');

select * from finish();
rollback;
