-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5828: a payment provider sends messages nobody can read, because the access of the business is missing. The operator reads it
-- in the list of the jobs, once for each business and provider and with the time of the first message, until the access is there
-- again. Rolled back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('00000000-0000-4000-8000-00001580' || lpad(n::text, 4, '0'))::uuid $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'unread-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(10 + n), 'Unread ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1) from generate_series(1, 2) n;
delete from public.maintenance_runs;
-- the real runs of the scheduler say nothing here: on another day they make every job late
delete from cron.job_run_details;
-- messages of [p_provider] for the business [p_business] cannot be read, or can be again: whether that is news
create function pg_temp.marks(p_business int, p_provider text, p_unread boolean) returns text language plpgsql as $f$
begin
  return public.payment_messages_unread_v1(pg_temp.u(p_business), p_provider, p_unread)::text;
exception when others then
  return sqlstate;
end $f$;
-- the job that finds out what became of online payments, as the operator reads it
create function pg_temp.job() returns jsonb language sql as $f$
  select x from jsonb_array_elements(public.jobs_state(now(), 100) -> 'jobs') x where x ->> 'job' = 'deskilo-payment-reconcile'
$f$;
create function pg_temp.items() returns text language sql as $f$
  select string_agg((i ->> 'kind') || ' ' || right(i ->> 'id', 2) || ' ' || (i ->> 'reason'), ', ' order by i ->> 'kind', i ->> 'id') from jsonb_array_elements(pg_temp.job() -> 'items') i
$f$;

select is((pg_temp.job() ->> 'stuck') || ' ' || coalesce(pg_temp.job() ->> 'done', 'no count'), '0 no count', 'nothing stands open');
select is(pg_temp.marks(11, 'mollie', true), 'true', 'the first message that cannot be read is news');
select is(pg_temp.marks(11, 'mollie', true) || ' ' || (select count(*) from public.maintenance_runs), 'false 1', 'the next one is none, and writes nothing');
select is((pg_temp.job() ->> 'state') || ': ' || pg_temp.items(), 'stuck: mollie_messages 11 payment_access_missing', 'the job needs a look, and says whose messages of which provider');
select is(pg_temp.job() ->> 'done', null, 'a mark is no record the job has done');
update public.maintenance_runs set failures = jsonb_set(failures, '{0,since}', '"2026-12-30T08:00:00+00:00"'), finished_at = finished_at - interval '2 days';
select is(pg_temp.marks(11, 'paypal', true) || ' ' || pg_temp.marks(12, 'mollie', true), 'true true', 'another provider and another business stand for themselves');
select is(pg_temp.items(), 'mollie_messages 11 payment_access_missing, mollie_messages 12 payment_access_missing, paypal_messages 11 payment_access_missing', 'each of them once');
select is((pg_temp.job() ->> 'stuck_since')::timestamptz, '2026-12-30 08:00+00'::timestamptz, 'the time is the one of the first message');
select is((select string_agg(right(l.workspace_id::text, 2) || ' ' || l.provider, ', ' order by l.workspace_id, l.provider) from public.payment_messages_unread_list_v1() l),
  '11 mollie, 11 paypal, 12 mollie', 'the job reads which access it has to ask for');
select is(pg_temp.marks(11, 'mollie', false) || ' ' || pg_temp.marks(11, 'mollie', false) || ' ' || pg_temp.items(),
  'true false mollie_messages 12 payment_access_missing, paypal_messages 11 payment_access_missing', 'with the access back that one goes, and the others stay');
delete from public.workspaces where id = pg_temp.u(12);
select is((select string_agg(right(l.workspace_id::text, 2) || ' ' || l.provider, ', ') from public.payment_messages_unread_list_v1() l) || ' | ' || pg_temp.items(),
  '11 paypal | paypal_messages 11 payment_access_missing', 'a business that is no longer here has nothing to repair');
select is(pg_temp.marks(11, 'cash', true) || ' ' || pg_temp.marks(11, null, true), 'DKN02 DKN02', 'only a payment provider sends messages');
select is(array(select r || ' ' || has_function_privilege(r, f, 'execute') from unnest(array['authenticated', 'service_role']) r, unnest(array[
    'public.payment_messages_unread_v1(uuid, text, boolean)', 'public.payment_messages_unread_list_v1()']) f order by 1),
  array['authenticated false', 'authenticated false', 'service_role true', 'service_role true'], 'the functions of the server alone keep and read it');

select * from finish();
rollback;
