-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The setup guide tells what is usual from what a person has set. A business of every kind, one second old, has nothing
-- a person set; what is changed is set, what is changed back is usual again, and a person can keep the usual value: that
-- counts for everybody who configures the business, until it is taken back. Rolled back.
begin;
select plan(31);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009941' || lpad(n::text, 4, '0'))::uuid;
$$;
-- from here on person [p_who] is the one who asks; null: nobody
create function pg_temp.is_person(p_who int) returns void language sql as $$
  select set_config('request.jwt.claims', case when p_who is null then ''
    else jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text end, true)
$$;
-- the business of person 1 of the kind [p_kind], made with the profile of the kind and its usual answers
create function pg_temp.opens(p_kind text) returns uuid language plpgsql as $f$
declare v uuid;
begin
  perform pg_temp.is_person(1);
  v := (public.create_business_v1(gen_random_uuid(), 'Usual ' || p_kind, 'FR', 'EUR', 'Europe/Paris', 'prod', false, null, '{}'::jsonb,
    (select jsonb_build_object('kind', k.code, 'more_kinds', '', 'shop_type', case when k.code = 'shop' then 'bakery' end,
       'profile_version', k.profile_version, 'profile_digest', k.profile_digest, 'flags', k.feature_profile)
       from public.business_kinds k where k.code = p_kind),
    '{"answers": {}, "levels": {}, "answer_sources": {}, "level_sources": {}, "undecided": [], "catalogue_version": 1}'::jsonb,
    '{"regime": "vat_registered", "rates": [{"label": "Standard", "percent": 20, "category": "S", "is_default": true}]}'::jsonb) ->> 'workspace_id')::uuid;
  return v;
end
$f$;
create temp table business (kind text primary key, id uuid);
-- what the guide says of the step [p_step] of the business of the kind [p_kind], under the key [p_key]
create function pg_temp.says(p_kind text, p_step text, p_key text default 'value') returns text language sql as $$
  select s ->> p_key from business b, jsonb_array_elements(public.workspace_setup_status(b.id) -> 'steps') s
   where b.kind = p_kind and s ->> 'step' = p_step
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'usual-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
do $$ begin insert into business select k.code, pg_temp.opens(k.code) from public.business_kinds k; end $$;

-- ── one second old ──
select is((select string_agg(b.kind || ' ' || (s ->> 'step') || ' ' || coalesce(s ->> 'value', 'says nothing'), ', ' order by b.kind, s ->> 'step')
             from business b, jsonb_array_elements(public.workspace_setup_status(b.id) -> 'steps') s
            where s ->> 'state' = 'ready' and coalesce(s ->> 'value', '') not in ('usual', 'missing')),
  null, 'a business of any kind, one second old, has nothing that a person set');


-- person 2 configures the business too, person 3 is a member who does not
insert into public.members (workspace_id, user_id, is_admin, status)
select b.id, pg_temp.u(n), n = 2, 'active' from business b, generate_series(2, 3) n where b.kind = 'coworking';
update public.workspaces w set role_permissions = w.role_permissions || '{"admin": ["manageConfiguration"]}'
 where w.id = (select id from business where kind = 'coworking');
-- the working days of the coworking space are [p_days]
create function pg_temp.opens_on(p_days jsonb) returns void language sql as $$
  update public.workspaces set booking_rules = booking_rules || jsonb_build_object('open_weekdays', p_days)
   where id = (select id from business where kind = 'coworking')
$$;
-- the acting person keeps the value of the step [p_step] of the coworking space, or sets it aside: what it reads then
create function pg_temp.keeps(p_step text) returns text language plpgsql as $f$
begin
  perform public.acknowledge_setup_step((select id from business where kind = 'coworking'), p_step);
  return pg_temp.says('coworking', p_step);
exception when others then
  return sqlstate;
end
$f$;
-- the acting person takes it back: what the step reads then
create function pg_temp.takes_back(p_step text) returns text language plpgsql as $f$
begin
  perform public.clear_setup_step_acknowledgement((select id from business where kind = 'coworking'), p_step);
  return pg_temp.says('coworking', p_step);
end
$f$;

select is(pg_temp.says('coworking', 'hours', 'state'), 'ready', 'the state of a usual step is what it was: ready');
select is((public.workspace_setup_status((select id from business where kind = 'coworking')) ->> 'version')::int, 9, 'the answer has a version of its own');

-- ── each start, compared by value ──
select is(array(select unnest(public.setup_usual_steps((select id from business where kind = 'coworking'))) order by 1),
  array['approvals', 'basics', 'hours', 'numbering', 'pricing', 'vat'], 'six steps of a new coworking space hold what every business starts with');
do $$ begin perform pg_temp.opens_on('[1, 2, 3, 4, 5, 6]'); end $$;
select is(pg_temp.says('coworking', 'hours'), 'set', 'other working days are set by a person');
do $$ begin perform pg_temp.opens_on('[1, 2, 3, 4, 5]'); end $$;
select is(pg_temp.says('coworking', 'hours'), 'usual', 'the usual days again are usual again');
update public.workspaces set booking_rules = booking_rules || '{"work_start_minutes": 540}' where id = (select id from business where kind = 'coworking');
select is(pg_temp.says('coworking', 'hours'), 'set', 'working hours of its own are set by a person');
update public.workspaces set booking_rules = booking_rules - 'work_start_minutes' where id = (select id from business where kind = 'coworking');

update public.workspaces set feature_flags = feature_flags || '{"numberSequences": true}' where id = (select id from business where kind = 'service');
select is(pg_temp.says('service', 'numbering'), 'usual', 'the numbers have the form they were made with');
update public.number_sequences set suffix = '-A' where workspace_id = (select id from business where kind = 'service') and journal = 'member';
select is(pg_temp.says('service', 'numbering'), 'set', 'another form of the numbers is set by a person');

insert into public.validation_policies (workspace_id, event_type, required_count) select id, 'expense', 1 from business where kind = 'coworking';
select is(pg_temp.says('coworking', 'approvals'), 'set', 'an approval rule is set by a person');

select is(pg_temp.says('coworking', 'pricing'), 'usual', 'the three seeded fees are usual');
update public.fee_bands set fee_cents = 0, overage_fee_cents = 0 where workspace_id = (select id from business where kind = 'coworking');
select is(pg_temp.says('coworking', 'pricing') || ' ' || pg_temp.says('coworking', 'pricing', 'state'), 'missing ready',
  'fees of nothing say no price yet, and the state stays ready');
select is(pg_temp.keeps('pricing'), '22023', 'a price nobody has said cannot be kept');
update public.fee_bands set fee_cents = 12000 where workspace_id = (select id from business where kind = 'coworking') and to_pct = 100;
select is(pg_temp.says('coworking', 'pricing'), 'set', 'a fee is set by a person');
update public.fee_bands set fee_cents = 0 where workspace_id = (select id from business where kind = 'coworking');
insert into public.packages (workspace_id, name, days, price_cents) select id, 'Ten days', 10, 9000 from business where kind = 'coworking';
select is(pg_temp.says('coworking', 'pricing'), 'set', 'a package with a price says what it costs, too');

-- ── VAT: a rate written with the business, and one of a later day ──
select is(pg_temp.says('service', 'vat'), 'usual', 'the rate the creation wrote is usual');
alter table public.workspaces disable trigger zz_system_columns_stamp;
update public.workspaces set created_datetime = created_datetime - interval '1 day' where id = (select id from business where kind = 'service');
alter table public.workspaces enable trigger zz_system_columns_stamp;
select is(pg_temp.says('service', 'vat'), 'set', 'a rate a day younger than the business was written by a person');

-- ── a person keeps what is usual ──
select is(pg_temp.keeps('hours'), 'set', 'the usual hours, kept, are set');
do $$ begin perform pg_temp.is_person(2); end $$;
select is(pg_temp.says('coworking', 'hours'), 'set', 'the yes of one person counts for the other who configures');
select is(pg_temp.takes_back('hours'), 'usual', 'either of them takes it back');
do $$ begin perform pg_temp.is_person(1); end $$;
select is(pg_temp.says('coworking', 'hours'), 'usual', 'taken back, it is usual for the first person, too');
select is(pg_temp.keeps('basics') || ' ' || pg_temp.takes_back('basics'), 'set usual', 'the same for the basics, which have no other proof');
select is(pg_temp.keeps('approvals'), '22023', 'what a person set has nothing to keep');
insert into public.readiness_acknowledgements (workspace_id, user_id, section, material_revision)
select id, pg_temp.u(1), 'hours', md5('hours:needs_configuration') from business where kind = 'coworking';
select is(pg_temp.says('coworking', 'hours'), 'usual', 'a yes given while the step was open and set aside is no yes to its values');
select is(pg_temp.keeps('hours'), 'set', 'the same person can still keep them');

-- ── "marked done" and "later" stay with the person ──
select is(pg_temp.keeps('new_members'), 'set', 'a step only a person can tell, marked done, is set');
do $$ begin perform pg_temp.is_person(2); end $$;
select is(pg_temp.says('coworking', 'new_members'), 'missing', 'for the other person it is still open');

-- ── who gets nothing ──
select is((select count(*)::int from business b, jsonb_array_elements(public.workspace_setup_status(b.id) -> 'steps') s
            where b.kind = 'coworking' and s ->> 'state' = 'not_applicable' and s ->> 'value' is not null), 0, 'a step that does not apply has no value');
do $$ begin perform pg_temp.is_person(3); end $$;
select throws_ok($$ select public.workspace_setup_status((select id from business where kind = 'coworking')) $$, 'DKN01', null, 'a member who does not configure the business gets nothing');
select throws_ok($$ select public.acknowledge_setup_step((select id from business where kind = 'coworking'), 'basics') $$, '42501', null, 'and keeps nothing');
select ok(not has_function_privilege('authenticated', 'public.setup_usual_steps(uuid)', 'execute'), 'the comparison is for the server alone');

select * from finish();
rollback;
