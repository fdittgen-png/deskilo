-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The notices about passes that end are written each on its own: one that cannot be written stops no other, takes no other's place and
-- is named in the answer and in the record of the job. A business at rest is passed by. Whoever is told, and when, is as before
-- (946_session_pass_ending). Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00025735' || lpad(n::text, 4, '0'))::uuid
$f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stuck-pass-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"services": true, "sessions": true, "sessionNotices": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(1), true, true, 'active', now() - interval '1 year' from generate_series(1, 2) n;
do $$ begin delete from public.push_config; end $$;

-- [p_n] passes of business [p_shop] that end in three days, each of its own product, numbered from [p_from]
create function pg_temp.passes(p_shop int, p_from int, p_n int) returns void language plpgsql as $f$
begin
  insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency)
  select pg_temp.u(p_from + 5000 + n), pg_temp.u(100 + p_shop), 'session_pass', 'Pass ' || p_from + n, 10, 180, 12000, 'EUR' from generate_series(1, p_n) n;
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(p_from + n), p.workspace_id, pg_temp.u(200 + p_shop), p.id,
         jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'validity_days', p.validity_days, 'category_ids', '[]'::jsonb, 'revision', p.revision),
         5, public.workspace_today(p.workspace_id) - 60, public.workspace_today(p.workspace_id) + 3, 'active', 'grant', pg_temp.u(200 + p_shop), 'test'
    from generate_series(1, p_n) n join public.session_entitlement_products p on p.id = pg_temp.u(p_from + 5000 + n);
end $f$;
-- the notices of the passes numbered in t.stuck cannot be written, with the code in t.code
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if position(new.entitlement_id::text in current_setting('t.stuck', true)) > 0 then
    raise exception 'this notice cannot be written' using errcode = current_setting('t.code');
  end if;
  return new;
end $f$;
create trigger zz_fault before insert on public.session_notices for each row execute function pg_temp.fault();
create function pg_temp.stuck(p_n int[], p_code text default '23514') returns void language sql as $f$
  select set_config('t.stuck', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true), set_config('t.code', p_code, true)
$f$;
-- which passes from the first of these numbers to the second have their notice, and how it stands
create function pg_temp.told(p_from int, p_to int) returns text language sql as $f$
  select coalesce(string_agg(right(n.entitlement_id::text, 3)::int || ' ' || n.state, ', ' order by n.entitlement_id), 'none')
    from public.session_notices n where n.entitlement_id between pg_temp.u(p_from) and pg_temp.u(p_to)
$f$;
-- a run of the job with a limit: its answer, or the code that ended it
create function pg_temp.run(p_limit int) returns text language plpgsql as $f$
begin
  return public.session_notices_dispatch(p_limit)::text;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
create function pg_temp.sent(p_limit int) returns text language sql as $f$ select coalesce(pg_temp.run(p_limit)::jsonb ->> 'sent', 'none') $f$;

-- ── three passes, the second cannot be written ──
do $$ begin perform pg_temp.passes(1, 300, 3); perform pg_temp.stuck(array[302]); end $$;
select is(pg_temp.sent(200) || ': ' || pg_temp.told(301, 303), '2: 301 sent, 303 sent', 'the first and the third get their notice in the same run');
select is((select r.failures -> 0 ->> 'item' from public.maintenance_runs r where r.job = 'session-notices' order by r.finished_at desc limit 1), 'pass:' || pg_temp.u(302), 'the record of the job names the second');
select is(to_jsonb(public.session_pass_endings_queue()) #- '{failures,0,since}', jsonb_build_object('queued', 0, 'failures',
            jsonb_build_array(jsonb_build_object('item', 'pass:' || pg_temp.u(302), 'reason', 'broken_rule'))), 'the answer says what was queued and what failed, with its reason');
select is(pg_temp.sent(200), '0', 'no other is told twice');
do $$ begin perform pg_temp.stuck('{}'); end $$;
select is(pg_temp.sent(200) || ': ' || pg_temp.told(301, 303), '1: 301 sent, 302 sent, 303 sent', 'once it can be written its holder is told');
select is((select r.failures from public.maintenance_runs r where r.job = 'session-notices' order by r.finished_at desc, r.started_at desc limit 1), '[]'::jsonb, 'and the job names nothing');

-- ── two passes, the first cannot be written ──
do $$ begin perform pg_temp.passes(1, 310, 2); perform pg_temp.stuck(array[311]); end $$;
select is(pg_temp.sent(200) || ': ' || pg_temp.told(311, 312), '1: 312 sent', 'one at the front stops nothing');
do $$ begin perform pg_temp.stuck('{}'); perform pg_temp.run(200); end $$;

-- ── more that cannot be written than a run may queue ──
do $$ begin perform pg_temp.passes(1, 320, 6); perform pg_temp.stuck(array[321, 322, 323]); end $$;
select is((public.session_notices_dispatch(2) - 'sent') || jsonb_build_object('keys', pg_temp.told(321, 326)),
          '{"answered": 0, "retried": 0, "reminders_queued": 0, "dropped": 0, "keys": "324 sent, 325 sent"}'::jsonb, 'three at the front take no place of the two behind them, and the run queues no more than it may');
select is(pg_temp.told(326, 326) || ', ' || pg_temp.sent(2) || ': ' || pg_temp.told(326, 326), 'none, 1: 326 sent', 'the next run takes the rest');
do $$ begin perform pg_temp.stuck('{}'); end $$;
select is(pg_temp.sent(200) || ': ' || pg_temp.told(321, 323), '3: 321 sent, 322 sent, 323 sent', 'and the three once they can be written');

-- ── a server that ends the run ──
do $$ begin perform pg_temp.passes(1, 330, 2); perform pg_temp.stuck(array[332], '53300'); end $$;
select is(pg_temp.run(200) || ': ' || pg_temp.told(331, 332), 'ERR 53300: none', 'a run that has to end ends');
do $$ begin perform pg_temp.stuck('{}'); perform pg_temp.run(200); end $$;
select is(pg_temp.told(331, 332), '331 sent, 332 sent', 'and the next one does its work');

-- ── a business at rest beside one that is not ──
do $$ begin
  perform pg_temp.passes(1, 340, 3);
  perform pg_temp.passes(2, 350, 1);
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away');
  perform set_config('deskilo.at_rest', '', true);
end $$;
select is(pg_temp.sent(2) || ': ' || pg_temp.told(341, 351), '1: 351 sent', 'the holder of the business beside is told, the three of the one at rest take no place');
select is((select count(*)::int from public.maintenance_runs r, jsonb_array_elements(r.failures) f where r.id = (select id from public.maintenance_runs where job = 'session-notices' order by finished_at desc, started_at desc limit 1)), 0, 'and are no failure');
do $$ begin delete from public.businesses_at_rest; perform set_config('deskilo.at_rest', '', true); end $$;
select is(pg_temp.sent(200) || ': ' || pg_temp.told(341, 343), '3: 341 sent, 342 sent, 343 sent', 'once it goes on its holders are told');

-- ── a pass that is written at the same moment by another run ──
do $$ begin perform pg_temp.passes(1, 360, 1); end $$;
create function pg_temp.first() returns trigger language plpgsql as $f$ begin return null; end $f$;
create trigger zz_none before insert on public.session_notices for each row execute function pg_temp.first();
select is(to_jsonb(public.session_pass_endings_queue()) -> 'queued', '0'::jsonb, 'a notice that was not written is not counted');
drop trigger zz_none on public.session_notices;
select is(to_jsonb(public.session_pass_endings_queue()) -> 'queued', '1'::jsonb, 'one that was is');
select is(has_function_privilege('authenticated', 'public.session_pass_endings_queue(integer)', 'execute') or has_function_privilege('anon', 'public.session_pass_endings_queue(integer)', 'execute'), false,
          'nobody signed in may run the queue');

select * from finish();
rollback;
