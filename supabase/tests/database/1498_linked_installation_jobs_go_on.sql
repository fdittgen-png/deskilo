-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The jobs that tell linked installations about people and memberships go on after a record that cannot be done. Of three persons, facts
-- or pages the one in the middle cannot be written: the first and the last are, nothing of the middle one stays, and it stands in the
-- record of the jobs with its reason. A second run does nothing twice; once the cause is gone it is done and nothing is stuck.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005623' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run of a job as the scheduler makes it: its answer, or the code of the error that ended it
create function pg_temp.run(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  execute p_sql into v;
  return v;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- what the latest row of a job says is stuck: the number of the test and the reason, or "nothing"
create function pg_temp.stuck(p_job text) returns text language sql as $f$
  select coalesce((select coalesce((select string_agg(replace(f ->> 'item', '00000000-0000-4000-8000-00005623', '') || ' ' || (f ->> 'reason'),
                                                      ', ' order by f ->> 'item' collate "C")
                                      from jsonb_array_elements(r.failures) f), 'nothing')
                     from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1), 'no row');
$f$;
-- since when the first record of the latest row is stuck
create function pg_temp.since(p_job text) returns text language sql as $f$
  select r.failures -> 0 ->> 'since' from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1;
$f$;
-- the rows of a job, and how often the latest was renewed
create function pg_temp.rows(p_job text) returns text language plpgsql as $f$
begin
  return (select count(*) || ' rows, repeated ' || (array_agg(r.repeats order by r.finished_at desc))[1] from public.maintenance_runs r where r.job = p_job);
end $f$;
-- a record named in t.fault cannot be written: what a rule of the database or a refusal of a function does to it
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if position((to_jsonb(new) #>> string_to_array(tg_argv[0], '.')) in current_setting('t.fault', true)) > 0 then
    raise exception 'this record cannot be written' using errcode = current_setting('t.code');
  end if;
  return new;
end $f$;
do $$ begin perform set_config('t.fault', '', true); perform set_config('t.code', '23514', true); end $$;
-- the records with these numbers cannot be written, with this code; none: every cause is gone
create function pg_temp.broken(p_code text, variadic p_n int[] default '{}') returns void language sql as $f$
  select set_config('t.fault', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true), set_config('t.code', p_code, true);
$f$;

create function pg_temp.iss() returns text language sql as $$ select 'https://p5623.test/auth/v1' $$;
create trigger zz_fault before update on public.identity_status_outbox for each row execute function pg_temp.fault('event_id');
create trigger zz_fault_new before insert on public.identity_status_outbox for each row execute function pg_temp.fault('subject');
create trigger zz_fault before update on public.membership_fact_outbox for each row execute function pg_temp.fault('event_id');
create trigger zz_fault before update on public.membership_snapshot_outbox for each row execute function pg_temp.fault('event_id');
create trigger zz_fault before insert or update on public.membership_fact_state for each row execute function pg_temp.fault('subject');
-- the states of three messages, first to last
create function pg_temp.states(p_table text, p_from int) returns text language plpgsql as $f$
declare v text;
begin
  execute format('select string_agg(t.state, '' '' order by t.event_id) from public.%I t where t.event_id in ($1, $2, $3)', p_table)
    into v using pg_temp.u(p_from + 1), pg_temp.u(p_from + 2), pg_temp.u(p_from + 3);
  return v;
end $f$;
-- the answers of the other installation to three messages, all received
create function pg_temp.answered(p_from int) returns void language sql as $f$
  insert into net._http_response (id, status_code, content, timed_out, created)
  select 562300000 + p_from + n, 200, '{"outcome": "applied"}', false, now() from generate_series(1, 3) n;
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goesonc-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
do $$ begin
  perform public.operator_set_installation_roles(array['personal_home', 'workspace_host']);
  delete from public.identity_authority;
  insert into public.identity_authority (kind, issuer) values ('native', pg_temp.iss());
  perform public.operator_enrol_installation(pg_temp.u(90), 'https://w5623.test', 'sb_publishable_w5623_key_123', array['workspace_host'], array['workspace@1']);
  perform public.operator_set_federation_key(pg_temp.u(90), 'outbound', 'identity_status', 'k1', repeat('i', 40));
end $$;
alter table public.identity_status_outbox disable trigger protect_federation_history;

-- ── the status of three persons, on its way ──
insert into public.identity_status_outbox (event_id, target_installation_id, issuer, subject, revision, status, issued_at, valid_until, body, state,
                                           attempts, last_attempt_at, net_request_id)
select pg_temp.u(100 + n), pg_temp.u(90), pg_temp.iss(), pg_temp.u(n)::text, n, 'erased', now() - make_interval(mins => 11 - n), now() + interval '10 minutes', '{}',
       'pending', 0, null, null from generate_series(1, 3) n;
do $$ begin perform pg_temp.broken('23514', 102); end $$;
select is((pg_temp.run('select public.identity_status_drain()')::jsonb ->> 'sent') || ' ' || pg_temp.states('identity_status_outbox', 100)
          || ' ' || pg_temp.stuck('identity-status-drain'), '2 sent pending sent identity_status:0102 broken_rule', 'two of three are sent');
do $$ begin
  update public.identity_status_outbox set net_request_id = 562300100 + revision, state = 'sent', last_attempt_at = now() where revision in (1, 3) and issuer = pg_temp.iss();
  perform pg_temp.broken('23514');
  update public.identity_status_outbox set net_request_id = 562300102, state = 'sent', last_attempt_at = now() where event_id = pg_temp.u(102);
  perform pg_temp.answered(100);
  perform pg_temp.broken('22P02', 102);
end $$;
select is((pg_temp.run('select public.identity_status_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.states('identity_status_outbox', 100)
          || ' ' || pg_temp.stuck('identity-status-drain'), '2 delivered sent delivered identity_status:0102 bad_value', 'the answers of two of three are written down');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is((pg_temp.run('select public.identity_status_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.stuck('identity-status-drain'), '1 nothing', 'then the third, and nothing is stuck');

-- ── the status of three persons, said again ──
do $$ begin
  update public.identity_status_outbox set state = 'expired', delivered_at = null, issued_at = now() - interval '1 day', valid_until = now() - interval '1 hour' where issuer = pg_temp.iss();
  perform pg_temp.broken('23514', 2);
end $$;
create function pg_temp.waiting() returns text language sql as $f$
  select string_agg(right(o.subject, 1), ' ' order by o.subject) from public.identity_status_outbox o where o.issuer = pg_temp.iss() and o.state = 'pending';
$f$;
select is(pg_temp.run('select public.identity_status_reissue()') || ' ' || pg_temp.waiting() || ' ' || pg_temp.stuck('identity-status-reissue'),
          '2 1 3 person:0002 broken_rule', 'two of three are said again');
select is(pg_temp.run('select public.identity_status_reissue()'), '0', 'the next run says none twice');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.identity_status_reissue()') || ' ' || pg_temp.waiting() || ' ' || pg_temp.stuck('identity-status-reissue'), '1 1 2 3 nothing', 'then the third');

-- ── the memberships, told to the personal home ──
do $$ begin
  delete from public.identity_authority;
  insert into public.identity_authority (kind, issuer, oidc_provider) values ('oidc', pg_temp.iss(), 'custom:deskilo');
  perform public.operator_set_personal_home('unset');
  perform public.operator_set_installation_roles(array['workspace_host']);
  perform public.operator_set_personal_home('endpoint', 'https://p5623.test', 'sb_publishable_p5623_key_123');
  perform public.operator_set_federation_key(pg_temp.u(91), 'outbound', 'membership_fact', 'k1', repeat('m', 40));
end $$;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(200 + n), 'Link ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n) from generate_series(1, 3) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(210 + n), pg_temp.u(200 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 3) n;
-- bound without the news of it, so that the job is the one that tells it
set local session_replication_role = replica;
insert into public.identity_bindings (installation_id, local_user_id, issuer, subject, verified_via)
select public.installation_id(), pg_temp.u(n), pg_temp.iss(), pg_temp.u(n)::text, 'native_authority' from generate_series(1, 3) n;
set local session_replication_role = origin;
do $$ begin
  perform pg_temp.broken('23514', 2);
end $$;
create function pg_temp.facts() returns text language sql as $f$
  select string_agg(right(s.subject, 1), ' ' order by s.subject) from public.membership_fact_state s where s.issuer = pg_temp.iss();
$f$;
select is((pg_temp.run('select public.membership_fact_reconcile()')::jsonb ->> 'changed') || ' ' || pg_temp.facts() || ' ' || pg_temp.stuck('membership-fact-reconcile'),
          '2 1 3 membership:0202:0002 broken_rule', 'the memberships of two of three are told');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is((pg_temp.run('select public.membership_fact_reconcile()')::jsonb ->> 'changed') || ' ' || pg_temp.facts() || ' ' || pg_temp.stuck('membership-fact-reconcile'),
          '1 1 2 3 nothing', 'then the third, and none twice');
do $$ begin
  update public.membership_fact_state set last_asserted_at = now() - interval '1 day' where issuer = pg_temp.iss();
  delete from public.membership_fact_outbox;
  perform pg_temp.broken('23514', 2);
end $$;
select is(pg_temp.run('select public.membership_fact_reconcile()')::jsonb ->> 'renewed', '2', 'two of three are renewed');
select is((select r.failures = jsonb_build_array(jsonb_build_object('item', 'membership_fact:' || (select md5(s.issuer || ' ' || s.subject || ' ' || s.network_id)
                                                                          from public.membership_fact_state s where s.subject = pg_temp.u(2)::text),
                                                                       'reason', 'broken_rule', 'since', r.failures -> 0 -> 'since'))
                from public.maintenance_runs r where r.job = 'membership-fact-reconcile' order by r.finished_at desc limit 1),
          true, 'and the third is named without the person');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is((pg_temp.run('select public.membership_fact_reconcile()')::jsonb ->> 'renewed') || ' ' || pg_temp.stuck('membership-fact-reconcile'), '1 nothing', 'then the third');

-- ── the messages about memberships ──
do $$ begin
  delete from public.membership_fact_outbox;
  insert into public.membership_fact_outbox (event_id, target_installation_id, issuer, subject, network_id, revision, status, asserted_at, valid_until, body,
                                             state, attempts, last_attempt_at, net_request_id)
  select pg_temp.u(300 + n), h.home_installation_id, pg_temp.iss(), 'f' || n, public.installation_id() || ':' || pg_temp.u(200 + n), n, 'active',
         now(), now() + interval '10 minutes', '{}', 'sent', 1, now(), 562300300 + n from public.membership_fact_home() h, generate_series(1, 3) n;
  insert into public.membership_snapshot_outbox (event_id, target_installation_id, snapshot_id, page, pages, watermark, entry_count, manifest_hash, asserted_at,
                                                 valid_until, body, state, attempts, last_attempt_at, net_request_id)
  select pg_temp.u(400 + n), h.home_installation_id, pg_temp.u(499), n, 3, 1, 0, repeat('a', 64), now(), now() + interval '10 minutes', '{}', 'sent', 1, now(),
         562300400 + n from public.membership_fact_home() h, generate_series(1, 3) n;
  perform pg_temp.answered(300);
  perform pg_temp.answered(400);
  perform pg_temp.broken('23514', 302, 402);
end $$;
select is((pg_temp.run('select public.membership_fact_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.states('membership_fact_outbox', 300) || ' ' || pg_temp.stuck('membership-fact-drain'),
          '2 delivered sent delivered membership_fact:0302 broken_rule', 'the answers to two of three facts are written down');
select is((pg_temp.run('select public.membership_snapshot_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.states('membership_snapshot_outbox', 400) || ' ' || pg_temp.stuck('membership-snapshot-drain'),
          '2 delivered sent delivered membership_snapshot:0402 broken_rule', 'and to two of three pages');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is((pg_temp.run('select public.membership_fact_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.stuck('membership-fact-drain') || ' '
          || (pg_temp.run('select public.membership_snapshot_drain()')::jsonb ->> 'settled') || ' ' || pg_temp.stuck('membership-snapshot-drain'),
          '1 nothing 1 nothing', 'then the third of each, and nothing is stuck');

select * from finish();
rollback;
