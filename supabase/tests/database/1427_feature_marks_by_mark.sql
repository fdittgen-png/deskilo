-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Saving one switch in a business that stores every switch asks each function about once, not each pair of a stored switch and a
-- function: that was some fifty thousand questions, and the save ran into the time limit. A mark that is still unanswered
-- stays through the save. The questions are counted, not timed. Rolled back.
begin;
select plan(5);
set local track_functions = 'all';

create function pg_temp.w() returns uuid language sql immutable as $f$ select '00000000-0000-4000-8000-000001427002'::uuid $f$;
-- how often the two questions "is it on" were asked in this transaction
create function pg_temp.asked() returns bigint language sql volatile as $f$
  select coalesce(pg_stat_get_xact_function_calls('public.feature_raw(jsonb,text)'::regprocedure), 0)
       + coalesce(pg_stat_get_xact_function_calls('public.feature_effective_in(jsonb,text)'::regprocedure), 0) $f$;
create temp table counted (step text primary key, asked bigint) on commit drop;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000001427001', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'marks1427@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, created_by, country_code, currency_code, timezone)
values (pg_temp.w(), 'Every switch', '00000000-0000-4000-8000-000001427001', 'FR', 'EUR', 'Europe/Paris');

-- every switch stored, quotes working without the customers they need
select set_config('deskilo.feature_marks', 'write', true);
update public.workspaces
   set feature_flags = (select jsonb_object_agg(e.feature_key, true) from public.feature_registry_entries e)
         || '{"billingCustomers": false, "memberTime": false, "customerQuotesWithoutNeeds": true}'
 where id = pg_temp.w();
select set_config('deskilo.feature_marks', '', true);

insert into counted values ('before', pg_temp.asked());
update public.workspaces set feature_flags = feature_flags || '{"memberTime": true}' where id = pg_temp.w();
insert into counted values ('after', pg_temp.asked());

select cmp_ok((select asked from counted where step = 'after'), '>', (select asked from counted where step = 'before'),
  'the questions of a save are counted');
select cmp_ok((select max(asked) - min(asked) from counted), '<', (select 2 * count(*) from public.feature_registry_entries),
  'a save asks at most about twice per function, not once per pair');
select is((select feature_flags -> 'memberTime' from public.workspaces where id = pg_temp.w()), 'true'::jsonb,
  'the switch is on');
select is((select feature_flags -> 'customerQuotesWithoutNeeds' from public.workspaces where id = pg_temp.w()), 'true'::jsonb,
  'the mark nobody answered stays');
update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": true}' where id = pg_temp.w();
select is((select feature_flags ? 'customerQuotesWithoutNeeds' from public.workspaces where id = pg_temp.w()), false,
  'and leaves once the need is on');

select * from finish();
rollback;
