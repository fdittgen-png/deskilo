-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Nobody has a plan that nobody chose. Whoever founds a business owes it nothing, in every kind of business; a person the
-- desk creates has the plan the desk picked, or none; whoever joins by themselves starts as the business says. An owner
-- without a plan takes the business's places. The plans nobody chose before this rule are listed with what they cost, and
-- end only when somebody who saw the list says so; a month that is invoiced stays. Rolled back.
begin;
select plan(57);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00546196' || lpad(n::text, 4, '0'))::uuid $$;
-- runs p_sql as person n: its text, or ERR with the code of the refusal
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- a step of the fixture: refused, it stops the file
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create temp table biz (key text primary key, id uuid not null);
create temp table ppl (key text primary key, id uuid not null);
create function pg_temp.b(p text) returns uuid language sql as $$ select id from biz where key = p $$;
create function pg_temp.p(p text) returns uuid language sql as $$ select id from ppl where key = p $$;
-- the membership of person n in a business
create function pg_temp.m(p text, n int) returns uuid language sql as $$
  select id from public.members where workspace_id = pg_temp.b(p) and user_id = pg_temp.u(n) $$;
create function pg_temp.terms(p_member uuid) returns text language sql as $$
  select subscription_pct || '/' || overage_policy from public.members where id = p_member $$;
-- what person n reads in the statement of a member, this month or [p_months] later: share, fee, balance
create function pg_temp.owes(n int, p_member uuid, p_months int default 0) returns text language sql as $$
  select concat_ws('|', s ->> 'subscription_pct', s ->> 'fee_cents', s ->> 'balance_cents')
    from (select pg_temp.must(n, format('select public.member_statement(%L, %L)::text', p_member,
            to_char(date_trunc('month', public.workspace_today((select workspace_id from public.members where id = p_member)))
                    + make_interval(months => p_months), 'YYYY-MM')))::jsonb as s) x $$;
-- a business with [p_flags], where the desk may enter a person without an account
create function pg_temp.found(n int, p_key text, p_flags jsonb, p_twin boolean default false) returns void language sql as $$
  insert into biz values (p_key, pg_temp.must(n, format('select public.create_workspace(%L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', %L, %L)',
    p_key, p_twin, p_flags || '{"membersDirectory": true, "managedProfiles": true}'))::uuid) $$;
create function pg_temp.person(n int, p_biz text, p_key text, p_share text default '') returns void language sql as $$
  insert into ppl values (p_key, pg_temp.must(n, format('select public.create_managed_member(%L, %L, ''{}''%s)', pg_temp.b(p_biz),
    jsonb_build_object('first_name', p_key, 'last_name', 'Test'), p_share))::uuid) $$;
-- a share given before this rule: by the system, so no change of it is on record
create function pg_temp.old_share(p_member uuid, p_share int default 100) returns void language plpgsql as $f$
begin
  perform set_config('deskilo.term_change_applying', 'on', true);
  update public.members set subscription_pct = p_share where id = p_member;
  perform set_config('deskilo.term_change_applying', '', true);
end $f$;
create function pg_temp.list(n int, p text) returns jsonb language sql as $$
  select pg_temp.must(n, format('select public.unchosen_plans_v1(%L)::text', pg_temp.b(p)))::jsonb $$;
create function pg_temp.listed(n int, p text) returns text language sql as $$
  select jsonb_array_length(l -> 'people') || '|' || (l ->> 'monthly_minor') from (select pg_temp.list(n, p) as l) x $$;
create function pg_temp.in_list(p text, p_member uuid) returns boolean language plpgsql as $f$
begin
  return exists (select 1 from public.unchosen_plan_people(pg_temp.b(p)) x where x.member_id = p_member);
end $f$;
-- the tap of person n on the list [p_seen]
create function pg_temp.clear(n int, p text, p_seen jsonb) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.unchosen_plans_clear_v1(%L, %L, %L)::text', pg_temp.b(p), p_seen ->> 'revision',
    array(select (x ->> 'member_id')::uuid from jsonb_array_elements(p_seen -> 'people') x))) $$;
-- the owner of the studio invoices this month to a person; [p_free] leaves the plan at a price of 0 while it is issued
create function pg_temp.bill(p_key text, p_kind text, p_free boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  if p_free then update public.fee_bands set fee_cents = 0 where workspace_id = pg_temp.b('yoga'); end if;
  if p_free then
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
    values (pg_temp.b('yoga'), pg_temp.p(p_key), 'charge', 'service', 1900, 'Mat', to_char(public.workspace_today(pg_temp.b('yoga')), 'YYYY-MM'));
  end if;
  v := pg_temp.must(5, format('select public.create_invoice(%L, %L, %L, null, false, %L)::text', pg_temp.b('yoga'), pg_temp.p(p_key),
    to_char(public.workspace_today(pg_temp.b('yoga')), 'YYYY-MM'), p_kind));
  if p_free then update public.fee_bands set fee_cents = 25000 where workspace_id = pg_temp.b('yoga') and to_pct = 100; end if;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'unchosen' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;

-- ── the founder ──
do $$ begin
  perform pg_temp.found(1, 'studio', '{"placeBooking": false, "sessions": true}', true);
  perform pg_temp.found(1, 'shop', '{"placeBooking": false, "goodsSales": true, "environmentPairs": true}');
  perform pg_temp.found(1, 'freelancer', '{"placeBooking": false, "invoicing": true}');
  perform pg_temp.found(1, 'cowork', '{"placeBooking": true}');
  -- its places
  perform pg_temp.must(1, format('select public.apply_workspace_template(%L, %L::uuid)::text', pg_temp.b('cowork'),
    (select id from public.workspace_templates where key = 'tiny')));
end $$;
select is(pg_temp.owes(1, pg_temp.m('studio', 1)), '0|0|0', 'the founder of a business without places owes nothing');
select is(pg_temp.owes(1, pg_temp.m('shop', 1)), '0|0|0', 'nor does the founder of a shop');
select is(pg_temp.owes(1, pg_temp.m('freelancer', 1)), '0|0|0', 'nor a freelancer');
select is(pg_temp.owes(1, pg_temp.m('cowork', 1)), '0|0|0', 'nor the founder of a business with places');
select is((select string_agg(m.subscription_pct::text, ',') from public.members m join public.workspaces w on w.id = m.workspace_id
            where w.pair_id = (select pair_id from public.workspaces where id = pg_temp.b('studio')) and m.is_owner), '0,0',
  'the founder has no plan on either side of the pair');
insert into biz select 'twin', pg_temp.must(1, format('select public.create_workspace_twin(%L)', pg_temp.b('shop')))::uuid;
select is(pg_temp.terms(pg_temp.m('twin', 1)), '0/blocked', 'nor in a twin made later');

-- ── a person the desk creates ──
do $$ begin
  perform pg_temp.person(1, 'studio', 'Lena');
  perform pg_temp.person(1, 'cowork', 'Half', ', 50');
  perform pg_temp.person(1, 'cowork', 'Whole', ', 100');
  perform pg_temp.person(1, 'cowork', 'Nobody');
end $$;
select is(pg_temp.owes(1, pg_temp.p('Lena')), '0|0|0', 'Lena, created in the studio, owes nothing');
select is(pg_temp.terms(pg_temp.p('Half')), '50/blocked', 'the desk picks a plan: the person has it');
select is(pg_temp.owes(1, pg_temp.p('Half')), '50|15000|-15000', 'and it costs what the level costs');
select is(pg_temp.terms(pg_temp.p('Nobody')), '0/blocked', 'the desk picks none: no plan, also where places are booked');
select is((select string_agg((payload ->> 'before') || '>' || (payload ->> 'after') || ' ' || status, ',') from public.events
            where type = 'subscription_change' and subject_member_id = pg_temp.p('Half')),
  '0>50 applied', 'the pick is on record once, as any change of plan');
select is(pg_temp.run_as(1, format('select public.create_managed_member(%L, ''{"first_name": "X"}'', ''{}'', 101)', pg_temp.b('cowork'))),
  'ERR DKN02', 'a share above the whole month is refused');

-- ── who joins by themselves ──
create function pg_temp.joins(n int, p text) returns text language sql as $$
  select pg_temp.must(n, format('select public.join_workspace(%L)', (select invite_code from public.workspaces where id = pg_temp.b(p)))) $$;
do $$ begin
  perform pg_temp.joins(2, 'studio');
  perform pg_temp.joins(2, 'cowork');
end $$;
select is(pg_temp.terms(pg_temp.m('studio', 2)), '0/blocked', 'without a configured default a business without places gives no plan');
select is(pg_temp.terms(pg_temp.m('cowork', 2)), '100/blocked', 'and one with places the whole month, as before');
do $$ begin
  perform pg_temp.must(1, format('select public.set_billing_rule(%L, ''new_member_defaults'', ''{"subscription_pct": 50, "overage_policy": "payg"}'')::text', b.id))
    from biz b where b.key in ('studio', 'cowork');
  perform pg_temp.joins(3, 'studio');
  perform pg_temp.joins(3, 'cowork');
  perform pg_temp.person(1, 'cowork', 'Desk');
end $$;
select is(pg_temp.terms(pg_temp.m('studio', 3)), '50/payg', 'with a configured default of 50, a joiner has 50');
select is(pg_temp.terms(pg_temp.m('cowork', 3)), '50/payg', 'in either kind of business');
select is(pg_temp.terms(pg_temp.p('Desk')), '0/blocked',
  'the default is not given to a person the desk creates, and no plan never pays as it goes');
select is(pg_temp.run_as(1, format('select public.set_billing_rule(%L, ''new_member_defaults'', ''{"subscription_pct": 0, "overage_policy": "payg"}'') is not null', pg_temp.b('cowork'))),
  'true', '"No plan" can be the default');
select is(pg_temp.run_as(1, format('select public.set_billing_rule(%L, ''new_member_defaults'', ''{"subscription_pct": -1}'')::text', pg_temp.b('cowork'))),
  'ERR DKN02', 'less than none cannot');
select is(pg_temp.run_as(1, format('select public.set_billing_rules(%L, ''{"new_member_defaults": {"subscription_pct": 0, "overage_policy": "payg"}}'')::text', pg_temp.b('cowork'))),
  '', 'the writer of all rules takes it too');
do $$ begin perform pg_temp.joins(4, 'cowork'); end $$;
select is(pg_temp.terms(pg_temp.m('cowork', 4)), '0/blocked', 'whoever joins then has no plan, and is not charged as they go');
-- somebody who left returns as a new member
update public.members set status = 'active' where id = pg_temp.m('cowork', 3);
update public.members set status = 'exited' where id = pg_temp.m('cowork', 3);
do $$ begin
  perform pg_temp.joins(3, 'cowork');
  perform pg_temp.must(1, format('select public.decide_workspace_application(%L, true)::text', pg_temp.m('cowork', 3)));
end $$;
select is(pg_temp.terms(pg_temp.m('cowork', 3)), '0/blocked', 'whoever comes back and is let in starts as a new member does');

-- ── a plan picked at creation follows the rule for plan changes ──
do $$ begin
  perform pg_temp.must(1, format('select public.set_billing_rule(%L, ''new_member_defaults'', ''{"subscription_pct": 0, "overage_policy": "payg"}'')::text', pg_temp.b('cowork')));
  perform pg_temp.person(1, 'cowork', 'At once', ', 50');
end $$;
select is(pg_temp.terms(pg_temp.p('At once')), '50/payg', 'without a rule the plan holds at once, with the configured answer beyond it');
update public.members set status = 'active', is_admin = true where id = pg_temp.m('cowork', 4);
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, validator_scope)
values (pg_temp.b('cowork'), 'subscription_change', 1, true, 'admins');
do $$ begin
  perform pg_temp.person(1, 'cowork', 'Asked', ', 50');
  perform pg_temp.person(1, 'cowork', 'Refused', ', 100');
  perform pg_temp.person(1, 'cowork', 'Zero', ', 0');
  perform pg_temp.person(1, 'cowork', 'Unsaid');
end $$;
-- the request about a person: how many, the share asked for, its status
create function pg_temp.asked(p_key text) returns text language sql as $$
  select count(*) || ' ' || coalesce(string_agg((payload ->> 'after') || ' ' || status, ','), '-') from public.events
   where type = 'subscription_change' and subject_member_id = pg_temp.p(p_key) $$;
create function pg_temp.decides(n int, p_key text, p_yes boolean) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.respond_to_event(%L, %L)::text', (select id from public.events
    where type = 'subscription_change' and subject_member_id = pg_temp.p(p_key)), p_yes)) $$;
select is(pg_temp.terms(pg_temp.p('Asked')) || ' ' || pg_temp.asked('Asked'), '0/blocked 1 50 pending',
  'with a rule the person has no plan and one request waits');
select is(pg_temp.owes(1, pg_temp.p('Asked')), '0|0|0', 'and nothing is on the statement');
select is(pg_temp.asked('Zero') || ' ' || pg_temp.asked('Unsaid'), '0 - 0 -', 'no plan asks for nothing');
select is(pg_temp.decides(4, 'Asked', true), '', 'another administrator accepts');
select is(pg_temp.terms(pg_temp.p('Asked')), '50/blocked', 'then the person has the plan');
do $$ begin perform pg_temp.decides(4, 'Refused', false); end $$;
select is(pg_temp.terms(pg_temp.p('Refused')) || ' ' || pg_temp.asked('Refused'), '0/blocked 1 100 rejected', 'declined, there is none');
select is(pg_temp.in_list('cowork', pg_temp.p('Half')) or pg_temp.in_list('cowork', pg_temp.p('Whole')), false,
  'a plan picked at creation is not in the list of plans nobody chose');
do $$ begin perform pg_temp.person(1, 'cowork', 'Agreed whole', ', 100'); perform pg_temp.decides(4, 'Agreed whole', true); end $$;
select is(pg_temp.terms(pg_temp.p('Agreed whole')) || ' ' || pg_temp.in_list('cowork', pg_temp.p('Agreed whole')), '100/blocked false',
  'nor is one accepted later');
delete from public.validation_policies where workspace_id = pg_temp.b('cowork') and event_type = 'subscription_change';
update public.members set is_admin = false, status = 'pending' where id = pg_temp.m('cowork', 4);

-- ── an owner without a plan takes their own places ──
update public.workspaces
   set booking_rules = booking_rules || '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"half_day","work_start_minutes":480,"half_boundary_minutes":720,"work_end_minutes":1080}',
       role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["makeReservations"]}'
 where id = pg_temp.b('cowork');
update public.members set status = 'active' where id = pg_temp.m('cowork', 4);
-- a morning next month, so that every booking of this file falls into one month
create function pg_temp.books(n int, p_days int) returns text language sql as $$
  select pg_temp.run_as(n, format($q$select public.create_reservation(%L, %L, null, %L, %L, false, null, null) is not null$q$, pg_temp.b('cowork'),
    (select id from public.seats where workspace_id = pg_temp.b('cowork') order by name, id limit 1),
    ((date_trunc('month', public.workspace_today(pg_temp.b('cowork'))) + interval '1 month')::date + p_days + time '08:00') at time zone 'Europe/Paris',
    ((date_trunc('month', public.workspace_today(pg_temp.b('cowork'))) + interval '1 month')::date + p_days + time '12:00') at time zone 'Europe/Paris')) $$;
select is(pg_temp.books(1, 3), 'true', 'the owner without a plan books a place');
select is(pg_temp.owes(1, pg_temp.m('cowork', 1), 1), '0|0|0', 'and owes nothing for it');
select is(pg_temp.books(4, 4), 'ERR DKK02', 'a member without a plan is refused, as before');
update public.members set subscription_pct = 1 where id = pg_temp.m('cowork', 1);
select is(pg_temp.books(1, 5), 'ERR DKK02', 'an owner with a plan has its allowance and no more');
update public.members set is_admin = true, co_owner = 'active' where id = pg_temp.m('cowork', 4);
select is(pg_temp.books(4, 7), 'true', 'a co-owner without a plan books as an owner does');

-- ── the plans nobody chose, from before ──
do $$ begin
  perform pg_temp.found(5, 'yoga', '{"placeBooking": false, "sessions": true, "invoicing": true, "adminInvoicing": true, "priceNegotiations": true}');
  perform pg_temp.old_share(pg_temp.m('yoga', 5));
  for i in 1 .. 4 loop
    perform pg_temp.person(5, 'yoga', 'Client ' || i);
    perform pg_temp.old_share(pg_temp.p('Client ' || i));
  end loop;
end $$;
select is(pg_temp.listed(5, 'yoga'), '5|125000', 'the list finds the founder and four clients, and 1250.00 a month');
select ok(pg_temp.in_list('yoga', pg_temp.m('yoga', 5)), 'the founder of a business from before is in it');

-- whoever chose, agreed or paid is not
do $$ begin
  perform pg_temp.person(5, 'yoga', 'Picked', ', 100');
  perform pg_temp.person(5, 'yoga', 'Changed');
  perform pg_temp.must(5, format('select public.request_subscription_change(%L, 100)::text', pg_temp.p('Changed')));
  perform pg_temp.person(5, 'yoga', 'Agreed');
  perform pg_temp.old_share(pg_temp.p('Agreed'));
  insert into public.price_negotiations (workspace_id, member_id, fee_cents, valid_from, status)
  values (pg_temp.b('yoga'), pg_temp.p('Agreed'), 20000, date_trunc('month', public.workspace_today(pg_temp.b('yoga')))::date, 'active');
  perform pg_temp.person(5, 'yoga', 'Logged');
  perform pg_temp.old_share(pg_temp.p('Logged'));
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.b('yoga'), 'subscription_change', 'created', pg_temp.m('yoga', 5), pg_temp.p('Logged'), '{"before": 50, "after": 100}', 'applied');
  perform pg_temp.person(5, 'yoga', 'Fifty');
  perform pg_temp.old_share(pg_temp.p('Fifty'), 50);
  perform pg_temp.person(5, 'yoga', 'Goes');
  perform pg_temp.old_share(pg_temp.p('Goes'));
  update public.members set overage_policy = 'payg' where id = pg_temp.p('Goes');
  perform pg_temp.person(5, 'yoga', 'Invoiced');
  perform pg_temp.old_share(pg_temp.p('Invoiced'));
end $$;
-- what an invoice needs, the answer about VAT with it
update public.workspaces set street = '1 rue du Test', city = 'Paris', postal_code = '75001', vat_regime = 'vat_registered', vat_id = 'FR12345678901'
 where id = pg_temp.b('yoga');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.b('yoga');
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.b('yoga'), 'Synthetic standard', 20, true);
update public.members set customer_capacity = 'consumer' where workspace_id = pg_temp.b('yoga');
select is(pg_temp.in_list('yoga', pg_temp.p('Invoiced')), true, 'a plan never invoiced is in the list');
-- the plan's own invoice, under a tax answer the business gave
select isnt(pg_temp.bill('Invoiced', 'full'), null, 'the month of a client is invoiced with its plan');
select is(pg_temp.in_list('yoga', pg_temp.p('Invoiced')), false, 'whoever was invoiced the plan is not in the list');
select is((select string_agg(k, ',' order by k) from unnest(array['Picked', 'Changed', 'Agreed', 'Logged', 'Fifty', 'Goes']) k
            where pg_temp.in_list('yoga', pg_temp.p(k))), null,
  'nor is anybody whose plan was picked, changed, agreed, logged, configured or goes with paying as they go');
select is(pg_temp.listed(5, 'yoga'), '5|125000', 'so the list is the same five');

-- somebody who joined by themselves saw the share only where places are booked or a share is configured
do $$ begin
  perform pg_temp.joins(6, 'yoga');
  update public.members set status = 'active' where id = pg_temp.m('yoga', 6);
  perform pg_temp.old_share(pg_temp.m('yoga', 6));
end $$;
select ok(pg_temp.in_list('yoga', pg_temp.m('yoga', 6)), 'whoever joined a business without places never saw a share');
update public.workspaces set billing_rules = coalesce(billing_rules, '{}') || '{"new_member_defaults": {"subscription_pct": 100}}' where id = pg_temp.b('yoga');
select is(pg_temp.listed(5, 'yoga'), '1|25000', 'with 100 configured the business chose it for everybody but its founder');
update public.workspaces set billing_rules = billing_rules - 'new_member_defaults' where id = pg_temp.b('yoga');
do $$ begin perform pg_temp.old_share(pg_temp.m('cowork', 2)); end $$;
update public.members set status = 'active' where id = pg_temp.m('cowork', 2);
update public.workspaces set billing_rules = billing_rules - 'new_member_defaults' where id = pg_temp.b('cowork');
select is(pg_temp.in_list('cowork', pg_temp.m('cowork', 2)), false, 'whoever joined a business with places saw the share first');
do $$ begin perform pg_temp.old_share(pg_temp.m('yoga', 6), 0); end $$;

-- ── taking them away ──
select is(pg_temp.run_as(6, format('select public.unchosen_plans_v1(%L)::text', pg_temp.b('yoga'))), 'ERR DKN01',
  'a member without the right to change shares does not read the list');
create temp table seen as select pg_temp.list(5, 'yoga') as l;
select is(pg_temp.clear(6, 'yoga', (select l from seen)), 'ERR DKN01', 'and takes nothing away');
do $$ begin
  perform pg_temp.person(5, 'yoga', 'Late');
  perform pg_temp.old_share(pg_temp.p('Late'));
end $$;
select is(pg_temp.clear(5, 'yoga', (select l from seen)), 'ERR DK409', 'a list that changed since it was read is refused');
select is(pg_temp.listed(5, 'yoga'), '6|150000', 'and every plan stands');
do $$ begin perform pg_temp.old_share(pg_temp.p('Late'), 0); end $$;
-- this client's month is invoiced, without a plan line: it stays, and the plan ends with the next month
select isnt(pg_temp.bill('Client 1', 'full', true), null, 'a month invoiced without a plan line');
create temp table frozen as select pg_temp.owes(5, pg_temp.p('Client 1')) as one, pg_temp.owes(5, pg_temp.p('Invoiced')) as two;
select is((pg_temp.clear(5, 'yoga', (select l from seen))::jsonb) - 'replayed', '{"changed": 5, "waiting": 0}'::jsonb,
  'the tap ends the five plans');
select is(pg_temp.listed(5, 'yoga') || ' ' || pg_temp.owes(5, pg_temp.m('yoga', 5)) || ' ' || pg_temp.owes(5, pg_temp.p('Client 2')),
  '0|0 0|0|0 0|0|0', 'nobody is left in the list, and the founder and the clients owe nothing');
select is((select concat_ws(' ', pg_temp.owes(5, pg_temp.p('Client 1')) = one, pg_temp.owes(5, pg_temp.p('Invoiced')) = two) from frozen),
  't t', 'an invoiced month is unchanged');
select is((select count(*)::int from public.events where workspace_id = pg_temp.b('yoga') and type = 'subscription_change' and payload ->> 'after' = '0'),
  4, 'each change of today is on record');
select is(pg_temp.clear(5, 'yoga', (select l from seen))::jsonb, '{"changed": 0, "waiting": 0, "replayed": true}'::jsonb,
  'the same tap again changes nothing');
-- where the business has a rule for a change of plan, the tap asks
do $$ begin perform pg_temp.old_share(pg_temp.p('Late')); end $$;
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, validator_scope)
values (pg_temp.b('yoga'), 'subscription_change', 2, true, 'admins')
on conflict do nothing;
delete from seen;
insert into seen select pg_temp.list(5, 'yoga');
select is(pg_temp.clear(5, 'yoga', (select l from seen))::jsonb ->> 'waiting' || ' ' || pg_temp.terms(pg_temp.p('Late')) || ' '
    || pg_temp.listed(5, 'yoga'),
  '1 100/blocked 0|0', 'under a rule for changes of plan it asks, and the person is not listed again');

select * from finish();
rollback;
