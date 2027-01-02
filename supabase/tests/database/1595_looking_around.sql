-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Looking around without an account (#5760): only the operator shows a business, only a made-up one at rest; a visitor reads with the eyes
-- of a made-up person and changes nothing by any way. The sweeps go through every table and every function of the database, so one
-- that is added later and lets a visitor through turns this file red. Rolled back.
begin;
select no_plan();

create function pg_temp.look_u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8593-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create function pg_temp.look_shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name order by environment limit 1
$f$;
-- one statement of a signed-in person: its answer, or ERR, the code and the reason
create function pg_temp.look_as(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.look_u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then concat_ws(' ', d::jsonb ->> 'reason', d::jsonb ->> 'part') end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- one call as the data service makes it: the role and the claims of the key, the hook, then the statement. Everything the call sets is
-- undone with it, as at the end of its transaction. The answer, or ERR with the code and the reason of the hook or of the statement.
create function pg_temp.look_call_of(p_look text, p_method text, p_path text, p_sql text, p_keep boolean default false, p_address text default '203.0.113.7',
                                     p_claims jsonb default '{"role": "anon"}') returns text language plpgsql as $f$
declare v text; d text; m text;
begin
  begin
    perform set_config('request.headers', jsonb_strip_nulls(jsonb_build_object('x-deskilo-look', p_look, 'cf-connecting-ip', p_address))::text, true),
            set_config('request.method', p_method, true), set_config('request.path', p_path, true), set_config('request.jwt.claims', p_claims::text, true),
            set_config('role', p_claims ->> 'role', true);
    perform public.mcp_pre_request();
    execute p_sql into v;
    if p_keep then
      reset role;
    else
      raise exception using errcode = 'ZZ593', message = coalesce(v, '');
    end if;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, m = message_text;
    v := case when sqlstate = 'ZZ593' then m
              when sqlstate = 'PGRST' then 'ERR ' || (m::jsonb ->> 'code') || ' ' || ((m::jsonb ->> 'details')::jsonb ->> 'reason') || ' ' || (d::jsonb ->> 'status')
              else 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '') end;
  end;
  perform set_config('request.headers', '', true), set_config('request.jwt.claims', '', true), set_config('request.path', '', true),
          set_config('request.method', '', true), set_config('deskilo.at_rest', '', true);
  return v;
end $f$;
-- the head of a call: a shop, a sight and the visit that runs
create function pg_temp.look_head(p_shop text, p_sight text) returns text language sql stable as $f$
  select pg_temp.look_shop(p_shop) || '/' || p_sight || '/' || current_setting('look.visit')
$f$;
create function pg_temp.look_read(p_shop text, p_sight text, p_table text, p_sql text) returns text language sql as $f$
  select pg_temp.look_call_of(pg_temp.look_head(p_shop, p_sight), 'GET', '/' || p_table, p_sql)
$f$;

-- person 1 runs the server; 2 owns Mill and Forge, 3 is a member of both; 4 owns Hidden; 5 owns Live, which has a real room
do $$
declare r text; v_shop text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.look_u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'look-' || n || '@town.example', '', now(), now(), now()
    from generate_series(1, 6) n;
  insert into public.platform_admins (user_id) values (pg_temp.look_u(1));
  foreach v_shop in array array['2 Mill', '2 Forge', '4 Hidden', '5 Live'] loop
    r := pg_temp.look_as(split_part(v_shop, ' ', 1)::int,
      format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', %L, ''{}'')::text', gen_random_uuid(), split_part(v_shop, ' ', 2), v_shop = '5 Live'));
    if r like 'ERR%' then raise exception 'fixture %: %', v_shop, r; end if;
  end loop;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.look_shop('Mill'), pg_temp.look_u(3), 'active'), (pg_temp.look_shop('Forge'), pg_temp.look_u(3), 'active');
end $$;

create function pg_temp.look_file(p_change jsonb default '{}') returns jsonb language sql immutable as $f$
  select '{"format": "deskilo.scenario", "version": 1, "key": "valley", "country": "FR", "currency": "EUR", "language": "fr", "time_zone": "Europe/Paris",
           "first_day": "2027-01-01", "last_day": "2027-06-30", "name": {"en": "A valley", "fr": "Une vallée"}, "about": {"en": "Two workshops."},
           "businesses": [{"name": "Mill", "about": {"en": "Grinds."}}, {"name": "Forge", "about": {"en": "Hammers."}}, {"name": "Live", "about": {"en": "Lives."}}]}'::jsonb || p_change
$f$;
create function pg_temp.look_save(p_change jsonb default '{}', n int default 1, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.look_as(n, format('select public.operator_save_look_scenario_v1(%L::jsonb) ->> ''key''', pg_temp.look_file(p_change)), p_aal)
$f$;
create function pg_temp.look_show(p_shop text, n int default 1, p_aal text default 'aal2', p_scenario text default 'valley') returns text language sql as $f$
  select pg_temp.look_as(n, format('select public.operator_show_business_v1(%L, %L)::text', coalesce(pg_temp.look_shop(p_shop), pg_temp.look_u(99)), p_scenario), p_aal)
$f$;
create function pg_temp.look_rest(p_shop text) returns text language sql as $f$
  select pg_temp.look_as(1, format('select public.operator_rest_business_v1(%L, ''other'') ->> ''at_rest''', pg_temp.look_shop(p_shop)))
$f$;

-- ── a scenario is a file ────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.look_save(), 'valley', 'the operator keeps the file of a scenario');
select is(pg_temp.look_save('{}', 2), 'ERR P0001', 'an owner does not');
select is(pg_temp.look_save('{}', 1, 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is((select string_agg(pg_temp.look_save(c::jsonb), ', ' order by i) from unnest(array[
    '{"format": "x"}', '{"key": "A b"}', '{"country": "XX"}', '{"currency": "ABC"}', '{"time_zone": "Mars"}', '{"language": "french"}', '{"last_day": "2026-01-01"}',
    '{"first_day": "soon"}', '{"businesses": []}', '{"name": {"fr": "Une vallée"}}', '{"about": {"en": "x", "xx": "y"}}',
    '{"businesses": [{"name": "Mill", "about": {"en": "a"}}, {"name": "Mill", "about": {"en": "b"}}]}']) with ordinality u(c, i)),
  'ERR DKR37 scenario format, ERR DKR37 scenario key, ERR DKR37 scenario country, ERR DKR37 scenario currency, ERR DKR37 scenario time_zone, ERR DKR37 scenario language, '
  || 'ERR DKR37 scenario days, ERR DKR37 scenario days, ERR DKR37 scenario businesses, ERR DKR37 scenario words, ERR DKR37 scenario words, ERR DKR37 scenario business_names',
  'a file that is not a scenario says which part is wrong');
select is(pg_temp.look_save('{"key": "kanton", "country": "CH", "currency": "CHF", "language": "de", "time_zone": "Europe/Zurich", "businesses": [{"name": "Alm", "about": {"en": "a"}}]}'),
  'kanton', 'another country, currency, language and time zone is only another file');

-- ── what may be shown ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.look_show('Mill'), 'ERR DKR37 not_at_rest', 'a business that works is not shown');
select is(pg_temp.look_show('Nowhere'), 'ERR DKR37 unknown_business', 'nor one that is not here');
select is(concat_ws(' ', pg_temp.look_rest('Mill'), pg_temp.look_rest('Forge'), pg_temp.look_rest('Hidden')), 'true true true', 'three go to rest');
update public.workspaces set environment = 'prod' where name = 'Live';
select is(pg_temp.look_rest('Live'), 'true', 'and a real one');
select is(pg_temp.look_show('Live'), 'ERR DKR37 not_a_test', 'a real business is never shown, at rest or not');
select is(pg_temp.look_show('Mill', 2), 'ERR P0001', 'its owner does not show it');
select is(pg_temp.look_show('Mill', 1, 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is(pg_temp.look_show('Hidden'), 'ERR DKR37 not_in_scenario', 'a business the scenario does not name is not shown');
select is(pg_temp.look_show('Mill', 1, 'aal2', 'kanton'), 'ERR DKR37 not_in_scenario', 'nor one of another scenario');

select is((select string_agg(a || ' ' || public.look_made_up_address(a), ', ' order by i) from unnest(array['a@example.com', 'a@mail.example.org', 'a@mill.example', 'a@mill.test',
    'a@x.invalid', 'a@myexample.com', 'a@example.com.fr', 'a@mill.fr', 'a@example.co']) with ordinality u(a, i)),
  'a@example.com true, a@mail.example.org true, a@mill.example true, a@mill.test true, a@x.invalid true, a@myexample.com false, a@example.com.fr false, a@mill.fr false, a@example.co false',
  'an address is made up when its domain is one for examples');
-- a statement of the server itself on a business at rest
create function pg_temp.look_write(p_sql text) returns void language plpgsql as $f$
begin
  perform public.rest_lets_migration();
  execute p_sql;
  perform public.rest_lets_nobody();
end $f$;
-- what a business with the address of a real person in this place says, and then the place is clean again
create function pg_temp.look_with(p_dirty text, p_clean text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform pg_temp.look_write(p_dirty);
  v := pg_temp.look_show('Mill');
  select string_agg((e ->> 'table') || ' ' || (e ->> 'count'), ', ') into d from jsonb_array_elements(public.look_real_addresses(pg_temp.look_shop('Mill'))) e;
  perform pg_temp.look_write(p_clean);
  return concat_ws(': ', v, d);
end $f$;
select is(pg_temp.look_with(format('update auth.users set email = ''ada@gmail.com'' where id = %L', pg_temp.look_u(3)),
                            format('update auth.users set email = ''look-3@town.example'' where id = %L', pg_temp.look_u(3))),
  'ERR DKR37 real_person: sign_in 1', 'a person who signs in with a real address keeps the business closed');
select is(pg_temp.look_with(format('update public.profiles set email = ''ada@firma.de'' where id = %L', pg_temp.look_u(3)),
                            format('update public.profiles set email = '''' where id = %L', pg_temp.look_u(3))),
  'ERR DKR37 real_person: profiles 1', 'so does a real address in a profile');
select is(pg_temp.look_with(format('insert into public.suppliers (workspace_id, supplier_number, name, contact) values (%L, ''S1'', ''Sand'', ''write to Ada@Firma.de, please'')', pg_temp.look_shop('Mill')),
                            'delete from public.suppliers where supplier_number = ''S1'''),
  'ERR DKR37 real_person: suppliers 1', 'and one in the middle of a text of any table');
select is(pg_temp.look_with(format('with i as (insert into public.space_inquiries (workspace_id, requester_user_id) values (%L, %L) returning id) insert into public.space_inquiry_messages (inquiry_id, author_user_id, body) select id, %L, ''call ada@firma.de'' from i',
                                   pg_temp.look_shop('Mill'), pg_temp.look_u(6), pg_temp.look_u(6)), 'delete from public.space_inquiries'),
  'ERR DKR37 real_person: space_inquiry_messages 1', 'and one in a table whose rows hang on a row of the business');
select is(pg_temp.look_with(format('insert into public.remote_business_links (link_id, workspace_id, inviting, side, member_id, state, peer_origin) '
      'select gen_random_uuid(), workspace_id, true, ''seller'', id, ''ended'', ''https://other.example'' from public.members where workspace_id = %L and user_id = %L', pg_temp.look_shop('Mill'), pg_temp.look_u(3)),
      'delete from public.remote_business_links'),
  'ERR DKR37 other_server', 'a business that had to do with one on another server is not shown');
select is(pg_temp.look_with(format('insert into public.platform_admins (user_id) values (%L)', pg_temp.look_u(2)), format('delete from public.platform_admins where user_id = %L', pg_temp.look_u(2))),
  'ERR DKR37 runs_the_server', 'who runs the server lends their sight to nobody');
select is((select count(*)::int from public.shown_businesses), 0, 'nothing is shown after all these refusals');

-- ── the door ────────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.look_list() returns text language sql as $f$
  select pg_temp.look_call_of('door', 'POST', '/rpc/look_scenarios_v1',
    $q$select coalesce((select string_agg((s ->> 'key') || ': ' || (select string_agg((b ->> 'name') || ' ' || (select string_agg(k, '+' order by k) from jsonb_each_text(b -> 'sights') p(k, who) where who::uuid is not null), ', ') from jsonb_array_elements(s -> 'businesses') b), '; ')
                          from jsonb_array_elements(public.look_scenarios_v1() -> 'scenarios') s), 'nothing')$q$)
$f$;
select is(pg_temp.look_list(), 'nothing', 'the page is empty while nothing is shown');
select is(pg_temp.look_show('Mill'), '{"open": false, "shown": true}', 'Mill is shown, and stays closed: its people also belong to Forge');
select is(pg_temp.look_list(), 'nothing', 'so the page does not name it yet');
select is(pg_temp.look_show('Forge'), '{"open": true, "shown": true}', 'with Forge shown too');
select is(pg_temp.look_list(), 'valley: Mill member+owner, Forge member+owner', 'both open, in the order of the file, each with who lends their sight');
select is(pg_temp.look_call_of(null, 'POST', '/rpc/look_scenarios_v1', 'select public.look_scenarios_v1()::text'), 'ERR 42501', 'without the header nobody without an account reads the list');
select is(pg_temp.look_as(6, $q$select jsonb_array_length(public.look_scenarios_v1() -> 'scenarios')::text$q$), '1', 'who is signed in reads it with their own sign-in');

do $$ begin
  perform set_config('look.visit', pg_temp.look_call_of('door', 'POST', '/rpc/look_enter_v1', 'select public.look_enter_v1() ->> ''visit''', true), true);
end $$;
select matches(current_setting('look.visit'), '^[0-9a-f-]{36}$', 'a visitor goes in and gets the number of the visit');
select is(pg_temp.look_read('Mill', 'owner', 'members', 'select count(*)::text from public.members where workspace_id = ' || quote_literal(pg_temp.look_shop('Mill'))), '2', 'and reads the people of Mill');
select is(pg_temp.look_read('Mill', 'owner', 'members', 'select auth.uid()::text'), pg_temp.look_u(2)::text, 'with the eyes of the owner');
select is(pg_temp.look_read('Mill', 'member', 'members', 'select auth.uid()::text'), pg_temp.look_u(3)::text, 'or of a member');
select is(pg_temp.look_read('Mill', 'owner', 'members', 'select public.is_owner_of(' || quote_literal(pg_temp.look_shop('Mill')) || ')::text'), 'true', 'the owner is the owner');
select is(pg_temp.look_read('Mill', 'member', 'members', 'select public.is_owner_of(' || quote_literal(pg_temp.look_shop('Mill')) || ')::text'), 'false', 'the member is not');
select is(pg_temp.look_read('Mill', 'owner', 'members', 'select auth.jwt() ->> ''aal'''), 'aal1', 'never with a second factor');
select is(pg_temp.look_call_of(pg_temp.look_head('Mill', 'owner'), 'POST', '/rpc/calendar_items',
  format('select (public.calendar_items(%1$L, now(), now() + interval ''1 day'', null, (select id from public.members where workspace_id = %1$L and user_id = %2$L)) is not null)::text',
         pg_temp.look_shop('Mill'), pg_temp.look_u(3))), 'true', 'the calendar of somebody else, whose reading is noted for anybody but a visitor');
select is(pg_temp.look_read('Mill', 'owner', 'workspaces', $q$select string_agg(distinct left(invite_code, 7), ',') from public.workspaces$q$), 'EXAMPLE', 'the code to join with is none');
select is(pg_temp.look_as(6, format('select public.join_workspace(%L)::text', (select invite_code from public.workspaces where name = 'Mill'))), 'ERR DKR24 at_rest', 'and joins nobody');

-- ── who is let in ───────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.look_try(p_look text, p_method text default 'GET', p_path text default '/members', p_claims jsonb default '{"role": "anon"}') returns text language sql as $f$
  select pg_temp.look_call_of(p_look, p_method, p_path, 'select ''in''', false, '203.0.113.7', p_claims)
$f$;
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner')), 'in', 'the head as the app sends it');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), 'GET', '/members', jsonb_build_object('role', 'authenticated', 'sub', pg_temp.look_u(6))), 'ERR DKR38 signed_in 403', 'nobody who is signed in');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), 'GET', '/members', '{"role": "service_role"}'), 'ERR DKR38 signed_in 403', 'nor the server itself');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), 'GET', '/members', '{"role": "anon", "client_id": "x"}'), 'ERR DKR38 signed_in 403', 'nor an assistant');
select is(pg_temp.look_try('hello'), 'ERR DKR38 malformed 400', 'no other words');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'admin')), 'ERR DKR38 malformed 400', 'no other sight');
select is(pg_temp.look_try(pg_temp.look_shop('Mill') || '/owner/' || pg_temp.look_u(1)), 'ERR DKR38 visit_over 401', 'no visit that never began');
select is(pg_temp.look_try(pg_temp.look_head('Hidden', 'owner')), 'ERR DKR38 not_shown 403', 'no business that is not shown');
select is(pg_temp.look_try(pg_temp.look_head('Live', 'owner')), 'ERR DKR38 not_shown 403', 'least of all a real one');
select is(pg_temp.look_try('door'), 'ERR DKR38 not_listed 403', 'the door opens nothing else');
select is(pg_temp.look_try('door', 'GET', '/rpc/look_enter_v1'), 'ERR DKR38 not_listed 403', 'and only as it is meant');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), 'POST', '/rpc/look_enter_v1'), 'ERR DKR38 not_listed 403', 'from inside no other visit begins');
select is(pg_temp.look_as(6, 'select public.look_enter_v1()::text'), 'ERR DKN01', 'nobody signed in begins one');
select is(pg_temp.look_as(6, format('select public.look_answer(%L, ''GET'', ''/members'')::text', pg_temp.look_head('Mill', 'owner'))), '{"no": "signed_in", "status": 403}', 'or asks whose eyes they are');

-- ── every table, every function ─────────────────────────────────────────────────────────────────────────────────────
-- each way of writing to each table of the database: refused before the statement runs
create function pg_temp.look_tables() returns text language plpgsql as $f$
declare v text := ''; r record; x text; m text; n int := 0;
begin
  for r in select c.relname::text as name from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p', 'f') order by 1 loop
    foreach m in array array['POST', 'PATCH', 'PUT', 'DELETE'] loop
      x := pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), m, '/' || r.name);
      n := n + 1;
      if x <> 'ERR DKR38 not_listed 403' then v := v || m || ' ' || r.name || ' ' || x || '; '; end if;
    end loop;
  end loop;
  if n < 1600 then v := v || 'only ' || n || ' tried'; end if;
  return v;
end $f$;
select is(pg_temp.look_tables(), '', 'no table takes a write from a visitor');
-- behind the hook stands the transaction itself: with the eyes of the owner, each table refuses each statement
create function pg_temp.look_statements() returns text language plpgsql as $f$
declare v text := ''; r record; x text; s text;
begin
  for r in select c.relname::text as name, (select a.attname from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and a.attidentity = '' order by a.attnum limit 1) as col
             from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') order by 1 loop
    foreach s in array array[format('insert into public.%I default values', r.name), format('update public.%I set %I = %I', r.name, r.col, r.col), format('delete from public.%I', r.name)] loop
      -- as the owner of the database, for whom no right and no rule stands in the way
      x := pg_temp.look_call_of(pg_temp.look_head('Mill', 'owner'), 'GET', '/members', 'do $q$ begin reset role; ' || s || '; end $q$');
      if x is distinct from 'ERR 25006' then v := v || left(s, 60) || ' ' || coalesce(x, 'null') || '; '; end if;
    end loop;
  end loop;
  return v;
end $f$;
select is(pg_temp.look_statements(), '', 'the transaction refuses each insert, update and delete, whatever the rights');
select is(pg_temp.look_read('Mill', 'owner', 'members', $q$do $x$ begin perform set_config('transaction_read_only', 'off', true); end $x$$q$), 'ERR 25001', 'and nobody turns that off within the call');

-- each function anybody may call: refused, or on the list
select is((select string_agg(p.proname, ', ' order by p.proname collate "C") from (select distinct proname from pg_proc where pronamespace = 'public'::regnamespace and prokind = 'f'
             and (has_function_privilege('authenticated', oid, 'execute') or has_function_privilege('anon', oid, 'execute'))) p
            where not exists (select 1 from public.look_readings r where r.kind = 'function' and r.name = p.proname)
              and pg_temp.look_try(pg_temp.look_head('Mill', 'owner'), 'POST', '/rpc/' || p.proname) <> 'ERR DKR38 not_listed 403'), null,
  'a function that is not on the list is refused');
select is((select string_agg(r.kind || ' ' || r.name, ', ') from public.look_readings r
            where case r.kind when 'table' then to_regclass('public.' || r.name) is null
                       else not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.name and has_function_privilege('authenticated', p.oid, 'execute')) end),
  null, 'the list names only what is there and may be called');
-- A function of the list that Postgres does not hold to reading by its own word: each was read by a person. A new one is read first, then added here.
select is((select string_agg(distinct p.proname, ', ' order by p.proname) from pg_proc p join public.look_readings r on r.kind = 'function' and r.name = p.proname
            where p.pronamespace = 'public'::regnamespace and p.provolatile = 'v'),
  'calendar_items, counter_hanging_receipts_v1, customer_order_rest_preview_v1, payment_invoice_capacity_v1, project_work_v1, workspace_clock_v1', 'the readings that are not declared as such');
select is((select string_agg(r.name, ', ' order by r.name) from public.look_readings r
            where r.name ~ '^(instance|operator|mcp|look|remote_link|kiosk|badge|invitation)_|_(set|save|delete|create|send|add|remove)(_v[0-9]+)?$|^(set|save|create|delete|send|add|remove|invite|join)_'),
  null, 'nothing of the server, of an assistant or with a word of writing is on it');

-- ── keys, codes, invitations, connections ───────────────────────────────────────────────────────────────────────────
-- a column with such a name that a signed-in person may read stands in a table closed to visitors, or was read by a person and is none
select is((select string_agg(c.relname || '.' || a.attname, ', ' order by c.relname, a.attname) from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v') and has_column_privilege('authenticated', c.oid, a.attnum, 'select')
              and a.attname ~ 'token|secret|password|pin_hash|invite_code|private_key|api_key|publishable_key|credential|webhook|badge|^connection$|^code_hash$'
              and not exists (select 1 from pg_policies p where p.tablename = c.relname and p.policyname = 'look_withheld')),
  'profiles.pin_hash, public_directory_sources.publishable_key, workspaces.invite_code',
  'no other readable column holds a key: the PIN is retired and always empty, the public key is public, and the code is replaced');
select is((select string_agg(p.tablename, ', ' order by p.tablename collate "C") from pg_policies p where p.policyname = 'look_withheld' and p.permissive = 'RESTRICTIVE' and p.cmd = 'ALL'),
  'accounting_connections, billing_access_grants, billing_party_link_codes, command_request, counter_tse_connections, invitations, member_badges, national_channel_authorisations, '
  || 'purchase_order_mail_settings, push_endpoints, workspace_templates', 'these are closed to visitors by a rule of their own');
select is((select string_agg(r.name, ', ') from public.look_readings r join pg_policies p on p.tablename = r.name and p.policyname = 'look_withheld' where r.kind = 'table'), null, 'and none of them is on the list');
do $$ begin
  perform pg_temp.look_write(format('insert into public.invitations (workspace_id, code, created_by, expires_at) values (%L, ''LOOKINV593'', %L, now() + interval ''1 day'')', pg_temp.look_shop('Mill'), pg_temp.look_u(2)));
end $$;
select is(pg_temp.look_as(2, 'select count(*)::text from public.invitations'), '1', 'the owner reads the invitation');
select is(pg_temp.look_read('Mill', 'owner', 'members', 'select count(*)::text from public.invitations'), '0', 'the visitor with the eyes of the owner does not, by whatever way the table is reached');
select is(pg_temp.look_read('Mill', 'owner', 'members', $q$select count(*)::text from jsonb_array_elements(public.my_settings(null)) s where s ->> 'key' like 'instance.%'$q$), '0', 'nor the settings of the server');

-- ── the lists of the orders and the quotes, a page at a time (1600) ─────────────────────────────────────────────────
do $$ begin
  perform pg_temp.look_write(format($q$update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}' where id = %L$q$, pg_temp.look_shop('Mill')));
  perform pg_temp.look_write(format($q$with who as (select workspace_id, id from public.members where workspace_id = %L and user_id = %L),
      o as (insert into public.customer_orders (workspace_id, subject_member_id) select workspace_id, id from who returning id, workspace_id),
      q as (insert into public.customer_quotes (workspace_id, subject_member_id) select workspace_id, id from who returning id, workspace_id),
      r as (insert into public.customer_order_revisions (order_id, workspace_id, revision, ordered_on) select id, workspace_id, 1, '2027-01-01' from o)
    insert into public.customer_quote_revisions (quote_id, workspace_id, revision, issued_on, valid_until) select id, workspace_id, 1, '2027-01-01', '2027-01-31' from q$q$,
    pg_temp.look_shop('Mill'), pg_temp.look_u(3)));
end $$;
-- what a visitor reads of a list: how many it finds, how many rows the page holds, and whether the call can only read
create function pg_temp.look_page(p_list text, p_sight text) returns text language sql as $f$
  select pg_temp.look_call_of(pg_temp.look_head('Mill', p_sight), 'POST', format('/rpc/customer_%s_page_v1', p_list),
    format($q$select concat_ws(' ', a ->> 'matched', jsonb_array_length(a -> %2$L), 'read only ' || current_setting('transaction_read_only')) from public.customer_%2$s_page_v1(%1$L, '{}', 50, null) a$q$,
           pg_temp.look_shop('Mill'), p_list))
$f$;
select is(pg_temp.look_page('orders', 'owner'), '1 1 read only on', 'a visitor reads a page of the orders with the eyes of the owner, in a call that can write nothing');
select is(pg_temp.look_page('quotes', 'owner'), '1 1 read only on', 'and a page of the quotes');
select is(pg_temp.look_call_of(pg_temp.look_head('Mill', 'owner'), 'POST', '/rpc/customer_orders_v1', format('select string_agg(o ->> ''order_id'', '','') from jsonb_array_elements(public.customer_orders_v1(%L)) o', pg_temp.look_shop('Mill'))),
  pg_temp.look_call_of(pg_temp.look_head('Mill', 'owner'), 'POST', '/rpc/customer_orders_page_v1', format('select string_agg(o ->> ''order_id'', '','') from jsonb_array_elements(public.customer_orders_page_v1(%L, ''{}'', 50, null) -> ''orders'') o', pg_temp.look_shop('Mill'))),
  'the page holds the order the whole list holds');
select is(pg_temp.look_page('orders', 'member') || ', ' || pg_temp.look_page('quotes', 'member'), 'ERR DKN01, ERR DKN01', 'with the eyes of a member neither, as the member');

-- ── nothing of a business that is not shown ─────────────────────────────────────────────────────────────────────────
do $$ begin
  insert into public.account_field_audience (user_id, field, audience) select pg_temp.look_u(4), f, 'signed_in' from unnest(array['identity', 'about', 'contact_channels']) f;
  update public.profiles set first_name = 'Hilda' where id = pg_temp.look_u(4);
end $$;
select is(pg_temp.look_read('Mill', 'owner', 'profiles', 'select string_agg(right(id::text, 1), '','' order by id) from public.profiles'), '2,3', 'the people of the shown businesses, and nobody else, whatever they show to others');
-- every table a signed-in person may read at all, with the eyes of the owner: no row that belongs to Hidden or Live
create function pg_temp.look_strangers() returns text language plpgsql as $f$
declare v text := ''; r record; x text; n int := 0;
begin
  for r in select c.relname::text as name from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v') and has_any_column_privilege('authenticated', c.oid, 'select') order by 1 loop
    x := pg_temp.look_read('Mill', 'owner', 'members', format('select count(*)::text from public.%I t where to_jsonb(t)::text ~ %L', r.name,
           concat_ws('|', pg_temp.look_shop('Hidden'), pg_temp.look_shop('Live'), pg_temp.look_u(4), pg_temp.look_u(5))));
    n := n + 1;
    if x not in ('0', 'ERR 42501') then v := v || r.name || ' ' || x || '; '; end if;
  end loop;
  if n < 300 then v := v || 'only ' || n || ' read'; end if;
  return v;
end $f$;
select is(pg_temp.look_strangers(), '', 'no table shows a row of a business that is not shown');

-- a paper that names a hidden partner closes the business until the partner is shown too
create function pg_temp.look_open_after(p_write text) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.look_write(p_write);
  v := pg_temp.look_show('Mill');
  return v || ' ' || pg_temp.look_try(pg_temp.look_head('Mill', 'owner')) || ' ' || pg_temp.look_as(1, $q$select string_agg(s ->> 'waits_for', '') from jsonb_array_elements(public.operator_shown_businesses_v1() -> 'shown') s where s ->> 'name' = 'Mill'$q$);
end $f$;
select is(pg_temp.look_open_after(format('insert into public.suppliers (workspace_id, supplier_number, name) values (%L, ''S2'', '' hidden'')', pg_temp.look_shop('Mill'))),
  '{"open": false, "shown": true} ERR DKR38 not_shown 403 ["Hidden"]', 'a supplier with the name of a hidden business closes it, and the operator reads which one is missing');
select is(pg_temp.look_open_after('delete from public.suppliers where supplier_number = ''S2'''), '{"open": true, "shown": true} in []', 'without it the business is open again');
select is(pg_temp.look_open_after(format('insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, request_id) select workspace_id, id, %L, gen_random_uuid() from public.members where workspace_id = %L and is_owner',
    pg_temp.look_shop('Hidden'), pg_temp.look_shop('Mill'))), '{"open": false, "shown": true} ERR DKR38 not_shown 403 ["Hidden"]', 'so does a link to a hidden business');
select is(pg_temp.look_try(pg_temp.look_head('Forge', 'owner')), 'ERR DKR38 not_shown 403', 'and Forge closes with it, because its people see Mill');
select is(pg_temp.look_open_after('delete from public.billing_party_links'), '{"open": true, "shown": true} in []', 'and opens with it');

-- ── limits ──────────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.look_enter(p_address text default '203.0.113.7') returns text language sql as $f$
  select regexp_replace(pg_temp.look_call_of('door', 'POST', '/rpc/look_enter_v1', 'select ''in'' || left(public.look_enter_v1() ->> ''visit'', 0)', true, p_address), '^in$', 'in')
$f$;
create function pg_temp.look_limit(p_key text, p_value int) returns void language sql as $f$
  select public.store_setting(null, p_key, to_jsonb(p_value), '', pg_temp.look_u(1))
$f$;
do $$ begin perform pg_temp.look_limit('instance.look_visits_per_visitor', 2); end $$;
select is(concat_ws(', ', pg_temp.look_enter(), pg_temp.look_enter(), pg_temp.look_enter('198.51.100.1')), 'in, ERR DKR38 visits_used, in', 'an address begins as many visits a day as the setting says, another one is not held up');
select is(concat_ws(', ', pg_temp.look_enter('2001:db8:1:2::1'), pg_temp.look_enter('2001:db8:1:2::ffff'), pg_temp.look_enter('2001:db8:1:2:3::1'), pg_temp.look_enter('2001:db8:1:3::1')),
  'in, in, ERR DKR38 visits_used, in', 'the addresses of one subscriber count as one');
select is((select visitors || ' of ' || visits from public.look_days), '4 of 6', 'the operator counts four visitors and six visits');
do $$ begin perform pg_temp.look_limit('instance.look_visits_per_day', 6); end $$;
select is(pg_temp.look_enter('198.51.100.9'), 'ERR DKR38 day_full', 'all visitors together have a limit as well');
-- a fingerprint is 32 random hexadecimal digits: looking for the digits of an address in it finds some by chance
select is((select count(*)::int from public.look_visits where caller !~ '^[0-9a-f]{32}$'), 0, 'no address is kept');
select is(pg_temp.look_as(1, $q$select public.operator_shown_businesses_v1() #>> '{days,0,visitors}'$q$), '4', 'the operator reads how many came');
select is(pg_temp.look_as(1, $q$select min(s ->> 'owner') from jsonb_array_elements(public.operator_shown_businesses_v1() -> 'shown') s where s ->> 'name' = 'Mill'$q$),
  (select min(p.display_name) from public.profiles p join public.shown_businesses b on b.owner_user = p.id where b.workspace_id = pg_temp.look_shop('Mill')::uuid),
  'and through whose eyes, by the name they go by where no first and last name is written');
update public.look_visits set ends_at = now() - interval '1 second';
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner')), 'ERR DKR38 visit_over 401', 'a visit ends');
-- the day after: the salt and the visits are gone, the two numbers stay
insert into public.look_days (day, visitors, visits) values ((now() at time zone 'UTC')::date - 1, 1, 1);
insert into public.look_visits (day, caller, ends_at) values ((now() at time zone 'UTC')::date - 1, 'x', now() - interval '1 hour');
do $$ begin
  perform pg_temp.look_limit('instance.look_visits_per_day', 100);
  perform set_config('look.visit', pg_temp.look_call_of('door', 'POST', '/rpc/look_enter_v1', 'select public.look_enter_v1() ->> ''visit''', true, '198.51.100.20'), true);
end $$;
select is((select string_agg((salt is null)::text || ' ' || visitors || ' ' || (select count(*) from public.look_visits v where v.day = d.day and v.caller = 'x'), ', ' order by day) from public.look_days d), 'true 1 0, false 5 0', 'of a day that is over only the two numbers stay');

-- ── taken away ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner')), 'in', 'a visitor is inside');
select is(pg_temp.look_as(2, format('select public.operator_hide_business_v1(%L)::text', pg_temp.look_shop('Mill'))), 'ERR P0001', 'the owner does not take the mark away');
select is(pg_temp.look_as(1, format('select public.operator_hide_business_v1(%L)::text', pg_temp.look_shop('Mill'))), '{"shown": false}', 'the operator does');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner')), 'ERR DKR38 not_shown 403', 'and the next call of whoever is inside is refused');
select is((select reason || ' ' || (invite_code not like 'EXAMPLE%')::text from public.businesses_at_rest r join public.workspaces w on w.id = r.workspace_id where w.name = 'Mill'), 'other true',
  'the business rests on, with a new code to join with');
select is(pg_temp.look_show('Mill'), '{"open": true, "shown": true}', 'shown once more');
select is((select r.reason from public.businesses_at_rest r where r.workspace_id = pg_temp.look_shop('Mill')), 'shown', 'it says why it rests');
select is(pg_temp.look_as(1, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.look_shop('Mill'))), 'false', 'the operator wakes it');
select is((select count(*)::int from public.shown_businesses where workspace_id = pg_temp.look_shop('Mill')), 0, 'and the mark is gone with the rest');
select is((select invite_code like 'EXAMPLE%' from public.workspaces where name = 'Mill'), false, 'the code visitors read opens nothing');
select is(pg_temp.look_try(pg_temp.look_head('Mill', 'owner')) || ', ' || pg_temp.look_try(pg_temp.look_head('Forge', 'owner')), 'ERR DKR38 not_shown 403, ERR DKR38 not_shown 403', 'nobody looks any longer, at Forge neither');
-- ── a copy that came from another server ─────────────────────────────────────────────────────────────────────────────
-- the load of a copy writes this reason itself, as scripts/business_move.py does
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.look_shop('Mill'), 'arrived');
select is(pg_temp.look_as(1, $q$select count(*)::text from jsonb_array_elements(public.operator_shown_businesses_v1() -> 'could_be') c where c ->> 'name' = 'Mill'$q$), '1', 'a copy from another server is offered to be shown');
select is(pg_temp.look_show('Mill')::jsonb ->> 'shown', 'true', 'and can be shown');
select is((select r.reason from public.businesses_at_rest r where r.workspace_id = pg_temp.look_shop('Mill')), 'arrived', 'it is still the copy that never started');
select matches(pg_temp.look_as(1, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.look_shop('Mill'))), '^ERR', 'so nobody wakes it, shown or not');
select is(pg_temp.look_as(1, format('select public.operator_hide_business_v1(%L)::text', pg_temp.look_shop('Mill'))), '{"shown": false}', 'it is taken away');
select is((select r.reason from public.businesses_at_rest r where r.workspace_id = pg_temp.look_shop('Mill')), 'arrived', 'and rests on as the copy it is');

select is((select string_agg(distinct action, ', ' order by action) from public.database_authority_audit where action ~ '^(business_(shown|hidden)|look_)'), 'business_hidden, business_shown, look_scenario_saved', 'the book of the server says who did what');

select * from finish();
rollback;
