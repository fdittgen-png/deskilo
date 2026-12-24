-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the business books or charges for a person without an account is settled by the business: no request waits for a
-- person who cannot answer, a rule that finds somebody else still asks them, and what waited before is booked or dropped by
-- one tap on exactly what was shown.
begin;
select plan(100);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000546102' || p)::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(s),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@subject-decides.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a5']) s;
update public.profiles set display_name = 'Marc' where id = pg_temp.u('a2');
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 (pg_temp.u('b1'),'Studio','FR','EUR','Europe/Paris',pg_temp.u('a1'),'prod','{}',
  '{"moneyTab":true,"services":true,"invoicing":true,"placeBooking":true}');
delete from public.validation_policies where workspace_id = pg_temp.u('b1');
-- Olga owns the business; Marc administrates it, later; Eva has an account; Hugo and Ines have none
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,managed_name,subscription_pct,overage_policy) values
 (pg_temp.u('c1'),pg_temp.u('b1'),pg_temp.u('a1'),true,true,'active','',0,'blocked'),
 (pg_temp.u('c2'),pg_temp.u('b1'),pg_temp.u('a2'),false,true,'paused','',0,'blocked'),
 (pg_temp.u('c3'),pg_temp.u('b1'),pg_temp.u('a3'),false,false,'active','',100,'payg'),
 (pg_temp.u('c6'),pg_temp.u('b1'),null,false,false,'active','Hugo',100,'payg'),
 (pg_temp.u('c7'),pg_temp.u('b1'),null,false,false,'active','Ines',100,'payg');
insert into public.levels(id,workspace_id,name) values (pg_temp.u('d1'),pg_temp.u('b1'),'L');
insert into public.offices(id,workspace_id,level_id,name,x,y,w,h) values (pg_temp.u('d2'),pg_temp.u('b1'),pg_temp.u('d1'),'O',0,0,10,10);
insert into public.desks(id,workspace_id,office_id,x,y,w,h) values (pg_temp.u('d3'),pg_temp.u('b1'),pg_temp.u('d2'),1,1,4,2);
insert into public.seats(id,workspace_id,desk_id,x,y) values (pg_temp.u('d4'),pg_temp.u('b1'),pg_temp.u('d3'),1,1);
insert into public.services(id,workspace_id,name,price_cents) values
 (pg_temp.u('51'),pg_temp.u('b1'),'Tea',380), (pg_temp.u('52'),pg_temp.u('b1'),'Mat',1690);

create function pg_temp.as_user(p_user text, p_sql text, p_delegated boolean default false) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end;
$$;
-- 'done', or the code of the refusal
create function pg_temp.does(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user, p_sql);
  return 'done';
exception when others then
  reset role;
  return sqlstate;
end;
$$;
create function pg_temp.charge(p_who text, p_service text, p_quantity int, p_cents int, p_request text) returns text language sql as $$
  select format('select public.record_service_charge_v1(%L,%L,%L,%L,%s,%L,%s)', pg_temp.u('b1'), pg_temp.u(p_request),
    pg_temp.u(p_who), pg_temp.u(p_service), p_quantity, to_char(now(), 'YYYY-MM'), p_cents);
$$;
create function pg_temp.answer(p_event uuid, p_accept boolean default true) returns text language sql as $$
  select format('select to_jsonb(true) from (select public.respond_to_event(%L, %L)) x', p_event, p_accept);
$$;
-- what the ledger holds for a person: how many entries of the kind, and their sum
create function pg_temp.ledger(p_who text, p_kind text default 'charge') returns text language sql as $$
  select count(*) || ' ' || coalesce(sum(amount_cents), 0) from public.ledger_entries
   where member_id = pg_temp.u(p_who) and kind = p_kind;
$$;
create function pg_temp.waiting(p_who text) returns int language sql as $$
  select count(*)::int from public.events where subject_member_id = pg_temp.u(p_who) and status = 'pending';
$$;
create function pg_temp.last_event(p_who text, p_type text, p_actor text default 'c1') returns uuid language sql as $$
  select id from public.events where subject_member_id = pg_temp.u(p_who) and type = p_type and actor_member_id = pg_temp.u(p_actor)
     and status = 'pending' limit 1;
$$;
-- a request as it was filed before: it waits
create function pg_temp.old(p_who text, p_type text, p_cents int, p_actor text default 'c1') returns void language sql as $$
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u('b1'), p_type, 'submitted', pg_temp.u(p_actor), pg_temp.u(p_who),
          jsonb_build_object('amount_cents', p_cents, 'name', 'Tea', 'quantity', 1, 'vat_percent', 0,
                             'period', to_char(now(), 'YYYY-MM'), 'record_id', gen_random_uuid()), 'pending');
$$;
create function pg_temp.stuck(p_user text, p_who text) returns jsonb language sql as $$
  select p from jsonb_array_elements(pg_temp.as_user(p_user, format('select public.stuck_decisions_v1(%L)', pg_temp.u('b1'))) -> 'people') p
   where p ->> 'member_id' = pg_temp.u(p_who)::text;
$$;
create function pg_temp.settle(p_who text, p_revision text, p_book boolean, p_request text) returns text language sql as $$
  select format('select public.stuck_decisions_settle_v1(%L,%L,%L,%L,%L)', pg_temp.u('b1'), pg_temp.u(p_request), pg_temp.u(p_who), p_revision, p_book);
$$;

-- ── 1. no rule: the owner finishes alone ────────────────────────────────
select is(pg_temp.as_user('a1', pg_temp.charge('c6','51',2,380,'e1')) ->> 'booked', 'true', 'a charge for a person without account is booked');
select is(pg_temp.as_user('a1', pg_temp.charge('c6','52',1,1690,'e2')) ->> 'booked', 'true', 'and the second one');
select is(pg_temp.ledger('c6'), '2 2450', 'a charge for a person without account reaches the ledger');
select is(pg_temp.as_user('a1', pg_temp.charge('c6','52',1,1690,'e2')) ->> 'replayed', 'true', 'the same request again is the first charge');
select is(pg_temp.ledger('c6'), '2 2450', 'and books nothing twice');
select is((select string_agg(distinct status || ' ' || right(actor_member_id::text, 2), ',') from public.events where subject_member_id = pg_temp.u('c6')),
  'confirmed c1', 'each is confirmed and names who recorded it');
select is(pg_temp.does('a1', format('select to_jsonb(public.record_payment(%L,%L,1000))', pg_temp.u('b1'), pg_temp.u('c6'))), 'done', 'a payment is recorded');
select is(pg_temp.ledger('c6','credit'), '1 1000', 'and credited at once');
select is(pg_temp.waiting('c6'), 0, 'nothing waits for Hugo');
select is((select count(*)::int from public.events where type = 'sole_decision' and workspace_id = pg_temp.u('b1')), 0,
  'without a rule there is no decision to note');

-- ── 2. a person with an account still decides ───────────────────────────
select is(pg_temp.as_user('a1', pg_temp.charge('c3','51',1,380,'e3')) ->> 'booked', 'false', 'a charge for Eva waits for her');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c3','service_charge'))), 'DKN01', 'the owner does not decide it');
select is(pg_temp.does('a3', pg_temp.answer(pg_temp.last_event('c3','service_charge'))), 'done', 'Eva does');
select is(pg_temp.ledger('c3'), '1 380', 'and then it is booked');

-- ── 3. a rule ───────────────────────────────────────────────────────────
insert into public.validation_policies(workspace_id, event_type, required_count, admins_may_validate) values
 (pg_temp.u('b1'), 'service_charge', 1, true);
select is(pg_temp.as_user('a1', pg_temp.charge('c7','51',1,380,'e4')) ->> 'booked', 'true', 'a rule that finds nobody else does not make it wait');
select is(pg_temp.ledger('c7'), '1 380', 'it is booked');
select is((select count(*)::int from public.events where type = 'sole_decision' and workspace_id = pg_temp.u('b1')), 1,
  'and it is noted that the owner decided alone');
update public.members set status = 'active' where id = pg_temp.u('c2');
select is(pg_temp.as_user('a1', pg_temp.charge('c7','52',1,1690,'e5')) ->> 'booked', 'false', 'a rule that names a second validator makes it wait');
select is(pg_temp.ledger('c7'), '1 380', 'nothing is booked meanwhile');
select is(pg_temp.stuck('a2','c7'), null, 'it is not among what waits for nobody');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c7','service_charge'))), 'DKN01', 'who recorded it does not decide it');
select is(pg_temp.does('a2', pg_temp.answer(pg_temp.last_event('c7','service_charge'))), 'done', 'the second validator says yes');
select is(pg_temp.ledger('c7'), '2 2070', 'and their yes books it');

-- everybody the rule asks said yes while the request still asked for the person's own
select pg_temp.old('c7', 'service_charge', 500);
insert into public.event_decisions(event_id, member_id, decision) values (pg_temp.last_event('c7','service_charge'), pg_temp.u('c2'), 'accept');
select is(pg_temp.stuck('a2','c7') ->> 'charges_minor', '500', 'a request with every yes it needs waits for nobody');
select is(pg_temp.does('a2', pg_temp.settle('c7', pg_temp.stuck('a2','c7') ->> 'revision', true, 'f0')), 'done', 'who said yes finishes it');
select is(pg_temp.ledger('c7'), '3 2570', 'once');
delete from public.validation_policies where workspace_id = pg_temp.u('b1');
update public.members set status = 'paused' where id = pg_temp.u('c2');

-- ── 4. an account later ─────────────────────────────────────────────────
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a5'))::text, true);
update public.members set user_id = pg_temp.u('a5') where id = pg_temp.u('c7');
select is(pg_temp.as_user('a1', pg_temp.charge('c7','51',1,380,'e6')) ->> 'booked', 'false', 'with an account Ines has her say');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c7','service_charge'))), 'DKN01', 'which the owner does not take');
update public.members set user_id = null where id = pg_temp.u('c7');
delete from public.events where subject_member_id = pg_temp.u('c7') and status = 'pending';

-- ── 5. bookings ─────────────────────────────────────────────────────────
create function pg_temp.book(p_who text, p_day int) returns text language sql as $$
  select format('select to_jsonb(public.admin_create_reservation_for(%L,%L,%L,%L,%L,null))', pg_temp.u('b1'), pg_temp.u(p_who), pg_temp.u('d4'),
    date_trunc('week', now()) + make_interval(days => p_day, hours => 9), date_trunc('week', now()) + make_interval(days => p_day, hours => 11));
$$;
create function pg_temp.booked(p_who text) returns text language sql as $$
  select r.status || ' ' || e.status from public.reservations r join public.events e on e.reservation_id = r.id and e.action = 'created'
   where r.member_id = pg_temp.u(p_who);
$$;
select is(pg_temp.does('a1', pg_temp.book('c7', 8)), 'done', 'the owner books for Ines');
select is(pg_temp.booked('c7'), 'reserved applied', 'a booking for a person without account stands at once');
select is(pg_temp.does('a1', pg_temp.book('c3', 9)), 'done', 'the owner books for Eva');
select is(pg_temp.booked('c3'), 'reserved pending', 'who confirms it herself');
select is(pg_temp.does('a1', format('select to_jsonb(true) from (select public.cancel_reservation(id) from public.reservations where member_id = %L) x', pg_temp.u('c3'))),
  'done', 'the booking is cancelled');
select is(pg_temp.waiting('c3'), 0, 'cancelling a booking leaves no pending request');

-- ── 6. what waited before ───────────────────────────────────────────────
select pg_temp.old('c6', 'service_charge', 760); select pg_temp.old('c6', 'service_charge', 1690);
select is(pg_temp.stuck('a1','c6') - 'revision' - 'member_id',
  '{"charges": 2, "charges_minor": 2450, "payments": 0, "payments_minor": 0}'::jsonb, 'the owner reads 2 charges for Hugo, 2450');
select is(pg_temp.stuck('a3','c6'), null, 'a member who may not decide them reads nothing');
create temp table seen as select pg_temp.stuck('a1','c6') ->> 'revision' as revision;
select is(pg_temp.does('a3', pg_temp.settle('c6', (select revision from seen), true, 'f1')), 'DKN01', 'and may not book them');
select is(pg_temp.does('a5', pg_temp.settle('c6', (select revision from seen), true, 'f1')), 'DKN01', 'nor may somebody from outside');
update public.events set payload = payload || '{"amount_cents": 1790}' where subject_member_id = pg_temp.u('c6') and status = 'pending'
  and payload ->> 'amount_cents' = '1690';
select is(pg_temp.does('a1', pg_temp.settle('c6', (select revision from seen), true, 'f2')), 'DK409', 'another amount than the one read is refused');
select is(pg_temp.ledger('c6'), '2 2450', 'and books nothing');
update seen set revision = pg_temp.stuck('a1','c6') ->> 'revision';
select is(pg_temp.as_user('a1', pg_temp.settle('c6', (select revision from seen), true, 'f3')) ->> 'charges_minor', '2550', 'Book them books what was read');
select is(pg_temp.ledger('c6'), '4 5000', 'in the ledger');
select is(pg_temp.as_user('a1', pg_temp.settle('c6', (select revision from seen), true, 'f3')) ->> 'replayed', 'true', 'the same tap again answers the first');
select is(pg_temp.does('a1', pg_temp.settle('c6', (select revision from seen), true, 'f4')), 'DK409', 'a second tap finds nothing left');
select pg_temp.old('c6', 'service_charge', 900); select pg_temp.old('c6', 'payment', 300);
update seen set revision = pg_temp.stuck('a1','c6') ->> 'revision';
select is(pg_temp.as_user('a1', pg_temp.settle('c6', (select revision from seen), false, 'f5')) ->> 'booked', 'false', 'Drop them drops the rest');
select is(pg_temp.ledger('c6') || ', ' || pg_temp.ledger('c6','credit'), '4 5000, 1 1000', 'without an entry');
select is(pg_temp.waiting('c6'), 0, 'and nothing waits any more');

-- ── 7. who may answer, for every kind of request the person would have a say on ─────────────────────────────────────
create function pg_temp.kinds() returns setof text language sql as $$
  select unnest(array['payment', 'reservation', 'service_charge', 'usage_record_delete']);
$$;
-- who is named as decider, and what the owner reads of the waiting request
create function pg_temp.deciders(p_event uuid) returns text language sql as $$
  select string_agg(right(d.member_id::text, 2), ',' order by d.member_id) from public.events e cross join lateral public.request_deciders(e) d where e.id = p_event;
$$;
create function pg_temp.waits(p_event uuid) returns jsonb language sql as $$
  select r - 'event_id' - 'can_withdraw' from jsonb_array_elements(
    pg_temp.as_user('a1', format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))) -> 'requests') r
   where r ->> 'event_id' = p_event::text;
$$;
update public.members set status = 'active' where id = pg_temp.u('c2');
select pg_temp.old('c6', k, 900) from pg_temp.kinds() k;
select pg_temp.old('c6', k, 900, 'c2') from pg_temp.kinds() k;
select is(pg_temp.deciders(pg_temp.last_event('c6', k)), 'c2', format('%s: the second validator is named', k)) from pg_temp.kinds() k;
select is(pg_temp.waits(pg_temp.last_event('c6', k)),
  '{"alone": false, "required": 1, "able": 1, "short": false, "who": ["Marc"], "more": 0}'::jsonb, format('%s: it waits for Marc', k)) from pg_temp.kinds() k;
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c6', k))), 'DKN01', format('%s: the owner who recorded it does not decide it alone', k)) from pg_temp.kinds() k;
select is(pg_temp.does('a2', pg_temp.answer(pg_temp.last_event('c6', k, 'c2'))), 'DKN01', format('%s: who recorded it and is no owner never decides it', k)) from pg_temp.kinds() k;
update public.members set status = 'paused' where id = pg_temp.u('c2');
select is(pg_temp.waits(pg_temp.last_event('c6', k)) - 'who' - 'more' - 'required' - 'able', '{"alone": true, "short": false}'::jsonb,
  format('%s: with nobody else the owner decides alone, and nobody reads that it cannot be answered', k)) from pg_temp.kinds() k;
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c6', k))), 'done', format('%s: and does', k)) from pg_temp.kinds() k;

-- ── 8. a rule is not passed by ──────────────────────────────────────────────────────────────────────────────────────
delete from public.events where subject_member_id = pg_temp.u('c6') and status = 'pending';
-- how a request was decided: its status and who said yes
create function pg_temp.decided(p_event uuid) returns text language sql as $$
  select e.status || ' ' || coalesce((select string_agg(right(d.member_id::text, 2) || ' ' || d.decision, ',') from public.event_decisions d
                                       where d.event_id = e.id), '-') from public.events e where e.id = p_event;
$$;
create function pg_temp.newest(p_type text) returns uuid language sql as $$
  select id from public.events where subject_member_id = pg_temp.u('c6') and type = p_type order by (status = 'pending') desc, decided_at desc limit 1;
$$;
create temp table was as select pg_temp.ledger('c6') as charges, pg_temp.ledger('c6', 'credit') as credits;
insert into public.validation_policies(workspace_id, event_type, required_count, admins_may_validate) values (pg_temp.u('b1'), 'service_charge', 2, true);
select is(pg_temp.as_user('a1', pg_temp.charge('c6','51',1,380,'e7')) ->> 'booked', 'false', 'a rule for two answers is not met by the owner alone: it waits');
select is(pg_temp.stuck('a1','c6'), null, 'and is not offered to be booked');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c6','service_charge'))), 'DKN01', 'nor does the owner decide it alone');
select pg_temp.old('c6', 'payment', 300);
create temp table told as select pg_temp.as_user('a1', pg_temp.settle('c6', pg_temp.stuck('a1','c6') ->> 'revision', true, 'f6')) as j;
select is((select (j ->> 'payments_minor') || ' ' || (j ->> 'charges') || ' ' || (j ->> 'stayed') from told), '300 0 1',
  'Book them books the payment without a rule and says that one request stays');
select is(pg_temp.ledger('c6'), (select charges from was), 'which is not booked');
update public.members set status = 'active' where id = pg_temp.u('c2');
insert into public.event_decisions(event_id, member_id, decision) values (pg_temp.last_event('c6','service_charge'), pg_temp.u('c2'), 'accept');
select is(pg_temp.stuck('a2','c6'), null, 'one yes of two does not finish it');
delete from public.events where subject_member_id = pg_temp.u('c6') and status = 'pending';

update public.validation_policies set required_count = 1, owner_required = true where workspace_id = pg_temp.u('b1');
select is(pg_temp.as_user('a2', pg_temp.charge('c6','51',1,380,'e8')) ->> 'booked', 'false', 'a rule that asks for the owner makes what Marc records wait');
select is(pg_temp.stuck('a2','c6'), null, 'and offers him nothing to book');
select pg_temp.old('c6', 'payment', 200);
select is(pg_temp.as_user('a2', pg_temp.settle('c6', pg_temp.stuck('a2','c6') ->> 'revision', true, 'f7')) ->> 'stayed', '1', 'his Book them leaves it');
select is(pg_temp.deciders(pg_temp.last_event('c6','service_charge','c2')), 'c1', 'it waits for the owner');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.last_event('c6','service_charge','c2'))), 'done', 'whose yes');
select is(pg_temp.ledger('c6'), '6 6280', 'books it');
insert into public.event_decisions(event_id, member_id, decision)
  select e.id, pg_temp.u('c2'), 'accept' from (select pg_temp.old('c6', 'service_charge', 100)) o, lateral (select pg_temp.last_event('c6','service_charge') as id) e;
select is(pg_temp.stuck('a2','c6'), null, 'a yes that is not the owner''s does not finish what asks for the owner');
delete from public.events where subject_member_id = pg_temp.u('c6') and status = 'pending';

delete from public.validation_policies where workspace_id = pg_temp.u('b1');
select is(pg_temp.as_user('a2', pg_temp.charge('c6','51',1,380,'e9')) ->> 'booked', 'true', 'without a rule what Marc records is booked');
select is(pg_temp.decided((pg_temp.as_user('a2', pg_temp.charge('c6','51',1,380,'e9')) ->> 'id')::uuid), 'confirmed c2 accept', 'and the decision has his name');
select is(pg_temp.does('a3', pg_temp.charge('c6','51',1,380,'ea')), 'DKN01', 'somebody without the right is refused');
select is(pg_temp.does('a3', format('select to_jsonb(public.record_payment(%L,%L,500))', pg_temp.u('b1'), pg_temp.u('c6'))), 'P0001', 'for a payment too');
update public.members set status = 'paused' where id = pg_temp.u('c2');
select is(pg_temp.does('a2', pg_temp.charge('c6','51',1,380,'eb')), 'DKN01', 'and so is an administrator who is not active');
select is(pg_temp.waiting('c6') || ', ' || pg_temp.ledger('c6'), '0, 7 6660', 'and nothing is written');
select is(pg_temp.as_user('a1', pg_temp.charge('c6','51',1,380,'ec'), true) ->> 'booked', 'false', 'an assistant settles nothing alone');
select is(pg_temp.decided(pg_temp.newest('service_charge')) || ', ' || pg_temp.ledger('c6'), 'pending -, 7 6660', 'it waits for a person');
select is(pg_temp.does('a1', format('select to_jsonb(public.settle_recorded_event(%L))', pg_temp.newest('service_charge'))), '42501', 'nobody calls the settling function themselves');

-- ── 9. the same request again, while something else of this person waits for another ────────────────────────────────
delete from public.events where subject_member_id = pg_temp.u('c6') and status = 'pending';
update public.members set status = 'active' where id = pg_temp.u('c2');
select pg_temp.old('c6', 'service_charge', 910); select pg_temp.old('c6', 'service_charge', 920, 'c2');
update seen set revision = pg_temp.stuck('a2','c6') ->> 'revision';
select is(pg_temp.as_user('a2', pg_temp.settle('c6', (select revision from seen), true, 'fa')) ->> 'charges_minor', '910', 'Marc books what he may decide');
select is(pg_temp.waiting('c6'), 1, 'what he recorded himself still waits');
select is(pg_temp.as_user('a2', pg_temp.settle('c6', (select revision from seen), true, 'fa')) - 'who' - 'booked' - 'payments' - 'payments_minor' - 'member_id',
  '{"charges": 1, "charges_minor": 910, "stayed": 1, "replayed": true}'::jsonb, 'the same tap again answers the first');
select is(pg_temp.does('a2', pg_temp.settle('c6', (select revision from seen), true, 'fb')), 'DKN01', 'a new one is refused: the rest is not his');
delete from public.events where subject_member_id = pg_temp.u('c6') and status = 'pending';

-- ── 10. a payment that belongs to no month ──────────────────────────────────────────────────────────────────────────
update was set credits = pg_temp.ledger('c6', 'credit');
select is(pg_temp.does('a1', format('select to_jsonb(public.record_standalone_payment_v1(%L,%L,700,null,null,null,null,%L))',
  pg_temp.u('b1'), pg_temp.u('c6'), pg_temp.u('fc'))), 'done', 'the owner records it for Hugo');
select is(pg_temp.waiting('c6'), 0, 'it waits for nobody');
select isnt(pg_temp.ledger('c6', 'credit'), (select credits from was), 'and is credited');

select * from finish();
rollback;
