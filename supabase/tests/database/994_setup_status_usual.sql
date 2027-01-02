-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The setup guide tells what is usual from what a person has set. A business of every kind, one second old, has nothing
-- a person set; what is changed is set, what is changed back is usual again, and a person can keep the usual value: that
-- counts for everybody who configures the business, until it is taken back. Rolled back.
begin;
select plan(60);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009941' || lpad(n::text, 4, '0'))::uuid;
$$;
-- from here on person [p_who] is the one who asks; null: nobody
create function pg_temp.is_person(p_who int) returns void language sql as $$
  select set_config('request.jwt.claims', case when p_who is null then ''
    else jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text end, true)
$$;
-- the business of person 1 of the kind [p_kind], made with the profile of the kind; an association also gives its usual
-- answer that its members pay a fee
create function pg_temp.opens(p_kind text) returns uuid language plpgsql as $f$
declare v uuid;
begin
  perform pg_temp.is_person(1);
  v := (public.create_business_v1(gen_random_uuid(), 'Usual ' || p_kind, 'FR', 'EUR', 'Europe/Paris', 'prod', false, null, '{}'::jsonb,
    (select jsonb_build_object('kind', k.code, 'more_kinds', '', 'shop_type', case when k.code = 'shop' then 'bakery' end,
       'profile_version', k.profile_version, 'profile_digest', k.profile_digest,
       'flags', k.feature_profile || case when k.code = 'association' then '{"subscriptionInvoices": true}'::jsonb else '{}'::jsonb end)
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
-- the first goal of the business of the kind [p_kind], in one line: the goal, its steps, how many are set, whether it is
-- reached, and the step that leads to it
create function pg_temp.goal(p_kind text) returns text language sql as $$
  select concat_ws(' ', g ->> 'goal', (select string_agg(x, '+') from jsonb_array_elements_text(g -> 'steps') x), g ->> 'done', g ->> 'reached',
           coalesce('next ' || public.setup_goal_next_step(s), 'nothing next'))
    from (select public.workspace_setup_status(b.id) as s from business b where b.kind = p_kind) a cross join lateral (select a.s -> 'first_goal' as g) f
$$;
do $$ begin insert into business select k.code, pg_temp.opens(k.code) from public.business_kinds k; end $$;

-- ── one second old ──
select is((select string_agg(b.kind || ' ' || (s ->> 'step') || ' ' || coalesce(s ->> 'value', 'says nothing'), ', ' order by b.kind, s ->> 'step')
             from business b, jsonb_array_elements(public.workspace_setup_status(b.id) -> 'steps') s
            where s ->> 'state' = 'ready' and coalesce(s ->> 'value', '') not in ('usual', 'missing')),
  null, 'a business of any kind, one second old, has nothing that a person set');


-- ── what comes first ──
select is(pg_temp.goal('shop'), 'invoice legal_identity+payment_methods 0 false next legal_identity', 'a shop: an invoice');
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 0 false next legal_identity', 'a service company: an invoice');
select is(pg_temp.goal('freelancer'), 'invoice legal_identity+payment_methods 0 false next legal_identity', 'a freelancer: an invoice');
select is(pg_temp.goal('studio'), 'class_booking session_services+session_timetable+member_rights 0 false next session_services', 'a studio: a class booked');
select is(pg_temp.goal('practice'), 'appointment session_services+session_practitioners+member_rights 0 false next session_services', 'a practice: an appointment');
select is(pg_temp.goal('salon'), 'appointment session_services+session_practitioners+member_rights 0 false next session_services', 'a salon: an appointment');
select is(pg_temp.goal('coworking'), 'place_booking places+pricing+member_rights 0 false next places', 'a coworking space: a place booked');
select is(pg_temp.goal('association'), 'membership_fee pricing+invite 0 false next pricing', 'an association: a membership fee; it has the fees step without having places');

-- the fees step belongs to a business with places, and to an association that charges its members
update public.workspaces set feature_flags = feature_flags || '{"subscriptionInvoices": true}' where id = (select id from business where kind = 'practice');
select is(pg_temp.says('practice', 'pricing', 'state'), 'not_applicable', 'a practice has no fees step, also when it invoices by the month');
update public.workspaces set feature_flags = feature_flags || '{"subscriptionInvoices": false}' where id = (select id from business where kind = 'association');
select is(pg_temp.says('association', 'pricing', 'state') || ' ' || pg_temp.goal('association'),
  'not_applicable invoice legal_identity+payment_methods 0 false next legal_identity', 'an association that charges its members nothing has no fees step, and an invoice comes first');

-- a studio that gives no sessions has the next goal of its kind
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = (select id from business where kind = 'studio');
select is(pg_temp.goal('studio'), 'invoice legal_identity+payment_methods 0 false next legal_identity', 'a studio without classes: an invoice');
-- a business that never said its kind, and one of a kind this table does not know
delete from public.setting_values where workspace_id = (select id from business where kind = 'practice') and key = 'business.kind';
select is(public.setup_first_goal((select id from business where kind = 'practice'), '[{"step": "session_services", "state": "blocked", "value": "missing"}, {"step": "places", "state": "not_applicable"}]') ->> 'goal',
  'class_booking', 'without a kind, the first goal of the usual order that has its function and a step that applies');
select is(public.setup_first_goal((select id from business where kind = 'practice'), '[{"step": "basics", "state": "ready", "value": "usual"}]') -> 'goal', 'null'::jsonb, 'no goal where none has a step, only what may be chosen');

-- the service company on its way to the first invoice
update public.workspaces set legal_id = '30326504500017', vat_id = 'FR40303265045', street = '1 rue du Test', city = 'Paris', postal_code = '75001'
 where id = (select id from business where kind = 'service');
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 1 false next payment_methods', 'who the business is: one of two');
update public.workspaces set payment_instructions = '{"iban": "FR7630006000011234567890189"}' where id = (select id from business where kind = 'service');
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 2 false nothing next', 'and its bank account: both');
create temp table issued (id uuid);
do $$
declare ws uuid := (select id from business where kind = 'service'); customer uuid; service jsonb; draft jsonb;
begin
  customer := public.billing_customer_create_v1(ws, '{"first_name": "Ada", "last_name": "Client", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}');
  service := to_jsonb(public.create_service_v1(ws, gen_random_uuid(), '{"name": "First service", "price_cents": 6000, "duration_minutes": 60, "supply_class": "general"}'));
  draft := to_jsonb(public.save_standalone_invoice_draft_v1(ws, null, null, customer, public.workspace_today(ws), public.workspace_today(ws) + 30, '', '', jsonb_build_array(jsonb_build_object(
    'description', 'First service', 'quantity', '1', 'unit_price', '60', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'service_id', service ->> 'id',
    'unit', '{"code": "piece", "label": "pc", "un_ece_code": "H87"}'::jsonb))));
  perform set_config('t.draft', draft::text, true);
end $$;
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 2 false nothing next', 'a draft is no invoice yet');
do $$
declare ws uuid := (select id from business where kind = 'service'); draft jsonb := current_setting('t.draft')::jsonb;
begin
  insert into issued select (public.issue_standalone_invoice_v1(ws, (draft ->> 'draft_id')::uuid, (draft ->> 'revision')::int, gen_random_uuid()) ->> 'invoice_id')::uuid;
end $$;
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 2 true nothing next', 'the first invoice is issued: reached');
do $$
declare ws uuid := (select id from business where kind = 'service'); batch uuid;
begin
  insert into public.sample_data_batches (workspace_id, request_id) values (ws, gen_random_uuid()) returning id into batch;
  insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
  select batch, ws, 'members', i.member_id from public.invoices i join issued on issued.id = i.id;
end $$;
select is(pg_temp.goal('service'), 'invoice legal_identity+payment_methods 2 false nothing next', 'an invoice to a sample person counts for nothing');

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

-- ── VAT: who charges none ──
-- what the guide says of the VAT step of the business [p_kind]: the state and the value
create function pg_temp.vat(p_kind text) returns text language sql as $$
  select pg_temp.says(p_kind, 'vat', 'state') || ' ' || pg_temp.says(p_kind, 'vat')
$$;
-- a freelancer in the country [p_country] who said at the creation that the business charges no VAT; its key is [p_key]
create function pg_temp.opens_untaxed(p_key text, p_country text, p_currency text, p_zone text) returns text language plpgsql as $f$
begin
  perform pg_temp.is_person(1);
  insert into business values (p_key, (public.create_business_v1(gen_random_uuid(), 'Untaxed ' || p_country, p_country, p_currency, p_zone, 'dev', false, null, '{}'::jsonb,
    (select jsonb_build_object('kind', k.code, 'more_kinds', '', 'shop_type', null, 'profile_version', k.profile_version, 'profile_digest', k.profile_digest,
       'flags', k.feature_profile) from public.business_kinds k where k.code = 'freelancer'),
    '{"answers": {}, "levels": {}, "answer_sources": {}, "level_sources": {}, "undecided": [], "catalogue_version": 1}'::jsonb,
    '{"regime": "not_subject"}'::jsonb) ->> 'workspace_id')::uuid);
  update public.workspaces set feature_flags = feature_flags || '{"vatManagement": true}' where id = (select id from business where kind = p_key);
  return (select count(*) from public.vat_rates r join business b on b.id = r.workspace_id where b.kind = p_key) || ' ' || pg_temp.vat(p_key);
end
$f$;
select is(pg_temp.opens_untaxed('untaxed FR', 'FR', 'EUR', 'Europe/Paris'), '0 ready usual', 'who said "no VAT" in France has answered the step, without a rate');
select is(pg_temp.opens_untaxed('untaxed US', 'US', 'USD', 'America/New_York'), '0 ready usual', 'and so has who said it in the United States, where the app knows no rate');
do $$ begin perform public.acknowledge_setup_step((select id from business where kind = 'untaxed US'), 'vat'); end $$;
select is(pg_temp.vat('untaxed US'), 'ready set', '"no VAT" can be kept');
alter table public.workspaces disable trigger user;
update public.workspaces set vat_regime_confirmed_at = null where id = (select id from business where kind = 'untaxed FR');
alter table public.workspaces enable trigger user;
select is(pg_temp.says('untaxed FR', 'vat') || ' ' || (pg_temp.says('untaxed FR', 'vat', 'state') = 'ready')::text, 'missing false', 'a place in VAT nobody confirmed stays open');
select is(pg_temp.vat('service'), 'ready set', 'a business with VAT and a rate in force');
update public.vat_rates set active = false where workspace_id = (select id from business where kind = 'service');
select is(pg_temp.says('service', 'vat') || ' ' || (pg_temp.says('service', 'vat', 'state') = 'ready')::text, 'missing false', 'with every rate switched off it has none');
update public.vat_rates set active = true, valid_from = public.workspace_today(workspace_id) + 1 where workspace_id = (select id from business where kind = 'service');
select is(pg_temp.says('service', 'vat'), 'missing', 'nor with one that begins tomorrow');
update public.vat_rates set valid_from = public.workspace_today(workspace_id) where workspace_id = (select id from business where kind = 'service');
select is(pg_temp.says('service', 'vat'), 'set', 'from that day on it has one');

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

-- ── who declares a business real ──
-- the acting person declares the coworking space [p_environment]: what it is then, or the refusal
create function pg_temp.declares(p_environment text) returns text language plpgsql as $f$
begin
  perform public.set_workspace_environment((select id from business where kind = 'coworking'), p_environment);
  return (select environment from public.workspaces where id = (select id from business where kind = 'coworking'));
exception when others then
  return sqlstate;
end
$f$;
select is(pg_temp.declares('dev') || ' ' || pg_temp.declares('prod'), 'dev DKN01', 'who configures the business and does not own it takes it back to a test, and does not declare it real');
update public.members set co_owner = 'active' where workspace_id = (select id from business where kind = 'coworking') and user_id = pg_temp.u(2);
select is(pg_temp.declares('prod'), 'prod', 'a co-owner counts as an owner');
do $$ begin perform pg_temp.is_person(3); end $$;
select is(pg_temp.declares('dev') || ' ' || pg_temp.declares('prod'), 'DKN01 DKN01', 'a member does neither');
do $$ begin perform pg_temp.is_person(2); end $$;

-- ── who gets nothing ──
select is((select count(*)::int from business b, jsonb_array_elements(public.workspace_setup_status(b.id) -> 'steps') s
            where b.kind = 'coworking' and s ->> 'state' = 'not_applicable' and s ->> 'value' is not null), 0, 'a step that does not apply has no value');
do $$ begin perform pg_temp.is_person(3); end $$;
select throws_ok($$ select public.workspace_setup_status((select id from business where kind = 'coworking')) $$, 'DKN01', null, 'a member who does not configure the business gets nothing');
select throws_ok($$ select public.acknowledge_setup_step((select id from business where kind = 'coworking'), 'basics') $$, '42501', null, 'and keeps nothing');
select ok(not has_function_privilege('authenticated', 'public.setup_usual_steps(uuid)', 'execute'), 'the comparison is for the server alone');

select * from finish();
rollback;
