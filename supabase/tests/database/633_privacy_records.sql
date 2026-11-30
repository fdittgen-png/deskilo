-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4534 (1036): the retention policies and data stores a business keeps on record. The owner keeps them with the right and the
-- feature, a plain member and a business with the feature off cannot; a period is 1 to 1200 months or none; a name is kept once
-- among the active records of a kind; a store, a notice and a hold name an active policy of their business, else DKX06; a notice
-- naming a policy shows its period from the record, and a policy retired later stays on it; a store keeps the policy it named; a
-- record is never deleted; the business's export carries them only to whoever reads them. Rolled back.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004534' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.policy(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.retention_policy_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
create function pg_temp.store(p_user int, p_ws int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.privacy_data_store_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(p_ws), p_body))
$f$;
create function pg_temp.publish(p_ws int, p_version text, p_policy text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.publish_privacy_notice(%L, %L, %L::jsonb)::text', pg_temp.u(p_ws), p_version,
    jsonb_build_object('controller', jsonb_build_object('name', 'Records 4534', 'contact', 'privacy@example.test'),
                       'rights_contact', 'privacy@example.test', 'recipients', '[]'::jsonb, 'retention_policy_id', p_policy)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'records' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Records 4534', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"memberDataExport": true, "privacyRecords": true, "accountingBook": true}',
   '{"admin": ["exportData"]}'),
  (pg_temp.u(102), 'Other 4534', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"memberDataExport": true, "privacyRecords": true}', default),
  (pg_temp.u(103), 'Off 4534', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"memberDataExport": true, "privacyRecords": false}', default);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01');

create temp table ids (k text primary key, id text);
grant all on ids to authenticated;
insert into ids select 'contracts', pg_temp.policy(1, 101, '{"name": "Contracts", "period_months": 120, "basis": "Commercial code, ten years"}')::jsonb ->> 'id';
insert into ids select 'marketing', pg_temp.policy(1, 101, '{"name": "Marketing", "period_months": 36, "basis": "Consent, three years"}')::jsonb ->> 'id';
insert into ids select 'other', pg_temp.policy(1, 102, '{"name": "Other", "period_months": 12, "basis": "Their own"}')::jsonb ->> 'id';

-- ── keeping a policy ──
select ok((select id from ids where k = 'contracts') is not null, 'the owner keeps a retention policy: a period and its basis');
select is(pg_temp.policy(2, 101, '{"name": "Mine", "period_months": 1, "basis": "x"}'), 'ERR DKN01', 'a plain member keeps none');
select is(pg_temp.policy(1, 103, '{"name": "Off", "period_months": 1, "basis": "x"}'), 'ERR DKN01', 'with the feature off, none is kept');
select is(pg_temp.policy(1, 101, '{"name": "Zero", "period_months": 0, "basis": "x"}'), 'ERR DKX06 period', 'a period is 1 to 1200 months');
select is(pg_temp.policy(1, 101, '{"name": "Words", "period_months": "ten", "basis": "x"}'), 'ERR DKX06 period', 'a period is a number of months');
select ok(pg_temp.policy(1, 101, '{"name": "Claims", "period_months": null, "basis": "As long as a claim can be made"}') not like 'ERR%',
          'a policy may name no period: as long as its basis says');
select is(pg_temp.policy(1, 101, '{"name": "contracts ", "period_months": 6, "basis": "x"}'), 'ERR DKX06 name',
          'two active policies of a business do not share a name');

-- ── a data store under a policy ──
select ok(pg_temp.store(1, 101, jsonb_build_object('name', 'Member files', 'purpose', 'Running the memberships',
            'retention_policy_id', (select id from ids where k = 'contracts'))) not like 'ERR%', 'a data store names its policy');
select is(pg_temp.store(1, 101, jsonb_build_object('name', 'Leak', 'purpose', 'x', 'retention_policy_id', (select id from ids where k = 'other'))),
          'ERR DKX06 policy', 'a store names a policy of its own business, or none');

-- ── a notice names a policy, and shows its period from the record ──
select ok(pg_temp.publish(101, 'v1', (select id from ids where k = 'marketing')) not like 'ERR%',
          'a notice is published naming a policy, without the retention in words');
select is(pg_temp.run_as(1, format('select (public.current_privacy_notice(%L) #>> ''{workspace,retention_policy,period_months}'')', pg_temp.u(101))),
          '36', 'the notice reads the period from the policy it names');
select is(pg_temp.publish(101, 'v2', (select id from ids where k = 'other')), 'ERR DKX06 policy',
          'a notice names a policy of its own business only');

-- ── retiring a policy ──
select ok(pg_temp.run_as(1, format('select public.retention_policy_retire_v1(%L, gen_random_uuid(), %L, true)::text',
            pg_temp.u(101), (select id from ids where k = 'marketing'))) not like 'ERR%', 'the owner retires a policy');
select is(pg_temp.run_as(1, format('select (public.current_privacy_notice(%L) #>> ''{workspace,retention_policy}'')::jsonb ->> ''retired''', pg_temp.u(101)))
          || ' ' || pg_temp.run_as(1, format('select (public.current_privacy_notice(%L) #>> ''{workspace,retention_policy,period_months}'')', pg_temp.u(101))),
          'true 36', 'a retired policy stays on the notice that names it, with its period');
select is(pg_temp.publish(101, 'v3', (select id from ids where k = 'marketing')), 'ERR DKX06 policy', 'a new notice does not name a retired policy');
select is(pg_temp.store(1, 101, jsonb_build_object('name', 'Mailing list', 'purpose', 'News', 'retention_policy_id', (select id from ids where k = 'marketing'))),
          'ERR DKX06 policy', 'a new store does not name a retired policy');

-- ── a hold names a policy ──
select is(pg_temp.run_as(1, format('select public.place_retention_hold(%L, null, null, ''Litigation'', %L) ->> ''retention_policy_id''',
            pg_temp.u(101), (select id from ids where k = 'contracts'))),
          (select id from ids where k = 'contracts'), 'a hold names an active policy of its business beside its reason');
select is(pg_temp.run_as(1, format('select public.place_retention_hold(%L, null, null, ''Audit'', %L)::text',
            pg_temp.u(101), (select id from ids where k = 'marketing'))),
          'ERR DKX06 policy', 'a hold does not name a retired policy');

-- ── the business's export carries the records to whoever reads them ──
create function pg_temp.exported(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format($q$select string_agg(e ->> 'table', ',' order by e ->> 'table')
                                          from jsonb_array_elements(public.export_workspace_records(%L)) e
                                         where e ->> 'table' in ('retention_policies', 'privacy_data_stores')$q$, pg_temp.u(101)))
$f$;
grant execute on function pg_temp.exported(int) to authenticated;
select is(pg_temp.exported(1), 'privacy_data_stores,retention_policies', 'the owner''s export carries the policies and the data stores');
select is(pg_temp.exported(3), 'null', 'an export by someone who may export but not keep the records carries neither');

-- ── never deleted ──
select is((select count(*)::int from public.retention_policies where workspace_id = pg_temp.u(101)), 3, 'every policy kept is there, retired or not');
select throws_ok(format('delete from public.retention_policies where id = %L', (select id from ids where k = 'marketing')),
                 'DKX06', null, 'a policy is retired, never deleted');

select * from finish();
rollback;
