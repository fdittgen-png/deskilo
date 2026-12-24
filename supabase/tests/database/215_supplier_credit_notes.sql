-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #2574 / 0470 (C2d of #2464): a supplier's credit note is applied to the
-- bill it reverses. Real roles; every refusal is followed by a readback.
-- Expected values are written by hand (a 144.00 bill, a 24.00 credit note,
-- 120.00 paid afterwards).
--   A refusals   B applying the credit   C paying what remains   D what a
--   credit is not (reversed, repeated, edited)   E a held, a paid and a
--   partly paid bill (793.43 billed, 97.59 credited)
-- NOT RUN here: two sessions racing the last of a payable.
begin;
select plan(43);


create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.as_err(p_user uuid, p_sql text) returns text
language plpgsql as $$
begin
  perform pg_temp.act_as(p_user);
  execute p_sql;
  reset role;
  return '';
exception when others then
  reset role;
  return sqlerrm;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.as_json(p_user uuid, p_sql text) returns jsonb
language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(p_user);
  execute p_sql into v;
  reset role;
  return v;
exception when others then
  reset role;
  return jsonb_build_object('error', sqlerrm);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.owner_err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return '';
exception when others then
  return sqlerrm;
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00002576' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.mem(n int, w text) returns uuid language sql as $$
  select id from public.members
   where user_id = pg_temp.u(n) and workspace_id = current_setting(w)::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.ev(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00002576e' || lpad(n::text, 3, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@supplierbills.test', '', now(), now(), now()
  from generate_series(1, 5) i;
-- 1 owner of A, 2 and 3 plain members of A, 4 a second admin of A, 5 owner of B.

select pg_temp.act_as(pg_temp.u(1));
select set_config('t.a', public.create_workspace('Supplier A', 'FR', 'EUR', 'Europe/Paris', 'prod', false, null)::text, true);
select pg_temp.act_as(pg_temp.u(5));
select set_config('t.b', public.create_workspace('Supplier B', 'FR', 'EUR', 'Europe/Paris', 'prod', false, null)::text, true);
reset role;
update public.workspaces
   set feature_flags = coalesce(feature_flags, '{}'::jsonb)
       || '{"services": true, "supplyExpenses": true, "purchases": true, "invoicing": true,
          "numberSequences": true, "vatManagement": true, "vatDeclarations": true, "inputVat": true}',
       street = '1 rue du Pilote', city = 'Pézenas', postal_code = '34120',
       vat_regime = 'vat_registered', vat_id = 'FR12345678901'
 where id = current_setting('t.a')::uuid;
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at, customer_capacity) values
 (current_setting('t.a')::uuid, pg_temp.u(2), false, false, 'active', 1, '2026-01-01', 'consumer'),
 (current_setting('t.a')::uuid, pg_temp.u(3), false, false, 'active', 1, '2026-01-01', 'consumer'),
 (current_setting('t.a')::uuid, pg_temp.u(4), false, true, 'active', 1, '2026-01-01', 'consumer');
insert into public.vat_rates (workspace_id, label, percent, is_default)
values (current_setting('t.a')::uuid, 'Synthetic standard', 20, true);
delete from public.fee_bands where workspace_id = current_setting('t.a')::uuid;
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (current_setting('t.a')::uuid, 0, 100, 3500, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Client', country_code = 'FR',
       street = '2 rue du Test', city = 'Pézenas', postal_code = '34120'
 where id = pg_temp.u(2);


create function pg_temp.rq(n int) returns uuid language sql as $$
  select ('c0000000-0000-4000-8000-00000000' || lpad(n::text, 4, '0'))::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.today() returns date language sql as $$
  select (now() at time zone 'Europe/Paris')::date;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.call(p_user uuid, p_sql text) returns jsonb language plpgsql as $$
begin
  return pg_temp.as_json(p_user, p_sql);
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.bill(p_ref text, p_gross int) returns text language sql as $$
  select jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(current_setting('t.a')::uuid), 'supplier_id', '00000000-0000-4000-8000-0000257600a1',
    'original_reference', p_ref, 'due_on', '2026-12-15', 'payer_kind', 'unpaid',
    'lines', jsonb_build_array(jsonb_build_object('description', 'Cleaning', 'gross_cents', p_gross,
      'net_cents', p_gross * 5 / 6, 'tax_cents', p_gross - p_gross * 5 / 6, 'tax_rate_percent', 20)))::text;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.decide(p_user uuid, p_purchase text, p_rev int, p_approve boolean, p_reason text, p_req int) returns jsonb
language plpgsql as $$
begin
  return pg_temp.as_json(p_user, format('select public.decide_purchase_v1(%L, %L, %s, %L, %L, %L)',
    current_setting('t.a'), p_purchase, p_rev, p_approve, p_reason, pg_temp.rq(p_req)));
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.paysup(p_user uuid, p_ob text, p_amount bigint, p_rev int, p_req int, p_paid_on date default null) returns jsonb
language plpgsql as $$
begin
  return pg_temp.as_json(p_user, format('select public.record_supplier_payment_v1(%L, %L, %s, %s, %L, %L, ''bank_transfer'', ''wire'')',
    current_setting('t.a'), p_ob, p_amount, p_rev, pg_temp.rq(p_req), coalesce(p_paid_on, pg_temp.today() - 1)));
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into public.suppliers (id, workspace_id, supplier_number, name) values
 ('00000000-0000-4000-8000-0000257600a1', current_setting('t.a')::uuid, '1', 'Net & Clair'),
 ('00000000-0000-4000-8000-0000257600a2', current_setting('t.a')::uuid, '2', 'Autre Fournisseur'),
 ('00000000-0000-4000-8000-0000257600b1', current_setting('t.b')::uuid, '1', 'Other Ltd');
create temp table seed_counts as select (select count(*) from public.ledger_entries) as ledger;

create function pg_temp.draft(p_json text, p_req int) returns text language sql as $$
  select (pg_temp.call(pg_temp.u(1), format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)',
    current_setting('t.a'), pg_temp.rq(p_req), p_json))) ->> 'purchase_id';
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.credit(p_ref text, p_gross int, p_original text, p_supplier text default '00000000-0000-4000-8000-0000257600a1') returns text
language sql as $$
  select (pg_temp.bill(p_ref, p_gross)::jsonb || jsonb_build_object('kind', 'credit_note', 'supplier_id', p_supplier)
          || case when p_original is null then '{}'::jsonb else jsonb_build_object('original_document_id', p_original) end)::text;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create function pg_temp.apply(p_user uuid, p_credit text, p_rev int, p_req int) returns jsonb language plpgsql as $$
begin
  return pg_temp.as_json(p_user, format('select public.apply_supplier_credit_note_v1(%L, %L, %s, %L)',
    current_setting('t.a'), p_credit, p_rev, pg_temp.rq(p_req)));
end;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the bill: 144.00, captured and sent by the owner, approved by the admin
select set_config('t.p1', pg_temp.draft(pg_temp.bill('NC-1', 14400), 1), true);
select pg_temp.call(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)', current_setting('t.a'), current_setting('t.p1'), pg_temp.rq(2)));
select pg_temp.decide(pg_temp.u(4), current_setting('t.p1'), 1, true, '', 3);
select set_config('t.ob', (select o.id::text from public.purchase_obligations o where o.purchase_id = current_setting('t.p1')::uuid), true);
-- a second bill, still pending
select set_config('t.p2', pg_temp.draft(pg_temp.bill('NC-2', 5000), 4), true);
select pg_temp.call(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)', current_setting('t.a'), current_setting('t.p2'), pg_temp.rq(5)));
-- the credit notes
select set_config('t.c1', pg_temp.draft(pg_temp.credit('AV-1', 2400, current_setting('t.p1')), 6), true);
select set_config('t.cnone', pg_temp.draft(pg_temp.credit('AV-0', 500, null), 7), true);
select set_config('t.cpend', pg_temp.draft(pg_temp.credit('AV-P', 500, current_setting('t.p2')), 8), true);
select set_config('t.cother', pg_temp.draft(pg_temp.credit('AV-S', 500, current_setting('t.p1'), '00000000-0000-4000-8000-0000257600a2'), 9), true);
select set_config('t.cbig', pg_temp.draft(pg_temp.credit('AV-B', 20000, current_setting('t.p1')), 10), true);
select set_config('t.czero', pg_temp.draft(pg_temp.credit('AV-Z', 0, current_setting('t.p1')), 11), true);

-- ── A: refusals ────────────────────────────────────────────────────────
select ok((pg_temp.apply(pg_temp.u(2), current_setting('t.c1'), 1, 20)::text) like '%may not decide purchases%', 'A: a plain member cannot apply a credit note');
select ok((pg_temp.apply(pg_temp.u(5), current_setting('t.c1'), 1, 21)::text) like '%not an active member%', 'A: nor a foreign owner');
select ok((pg_temp.apply(pg_temp.u(1), current_setting('t.c1'), 1, 22)::text) like '%another person must apply%', 'A: whoever captured the credit note does not apply it');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.c1'), 9, 23)::text) like '%stale revision%', 'A: a stale revision is refused');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.p1'), 1, 24)::text) like '%only a credit note%', 'A: a bill is not applied to a bill');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.cnone'), 1, 25)::text) like '%name the bill%', 'A: a credit note without its bill is refused');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.cpend'), 1, 26)::text) like '%approved first%', 'A: the bill must be approved first');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.cother'), 1, 27)::text) like '%same supplier%', 'A: another supplier''s credit note is refused');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.cbig'), 1, 28)::text) like '%larger than its bill%', 'A: a credit note larger than its bill is refused');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.czero'), 1, 29)::text) like '%needs an amount%', 'A: a credit note without an amount is refused');
select is((select count(*)::int from public.purchase_settlement_allocations where kind = 'credit'), 0, 'A: readback: no refusal wrote an allocation');
select is((select string_agg(distinct state, ',') from public.purchase_documents where kind = 'credit_note'), 'draft', 'A: and every credit note is still a draft');

-- ── B: applying the credit ─────────────────────────────────────────────
select set_config('t.ap', pg_temp.apply(pg_temp.u(4), current_setting('t.c1'), 1, 30)::text, true);
select is(current_setting('t.ap')::jsonb ->> 'state', 'approved', 'B: another person with approveExpenses applies the 24.00 credit note');
select is((current_setting('t.ap')::jsonb #>> '{obligation,paid_cents}') || '/' || (current_setting('t.ap')::jsonb #>> '{obligation,remaining_cents}'), '2400/12000',
  'B: golden: 24.00 is credited, 120.00 remains to pay');
select is((select concat_ws('/', a.kind, a.amount_cents, (a.credit_document_id = current_setting('t.c1')::uuid)::text, coalesce(a.payment_id::text, 'none'))
             from public.purchase_settlement_allocations a where a.obligation_id = current_setting('t.ob')::uuid), 'credit/2400/true/none',
  'B: the allocation names the credit note and no payment');
select is((select concat_ws('/', d.state, (d.decided_by_member_id = pg_temp.mem(4, 't.a'))::text, d.supplier_snapshot ->> 'name')
             from public.purchase_documents d where d.id = current_setting('t.c1')::uuid), 'approved/true/Net & Clair',
  'B: the credit note is approved by the applier, with the bill''s snapshots');
select is(current_setting('t.ap')::jsonb #>> '{obligation,allocations,0,method}', 'credit', 'B: the allocation reads as a credit');
select is(current_setting('t.ap')::jsonb #>> '{obligation,allocations,0,reference}', 'AV-1', 'B: with the credit note''s reference');
select is(pg_temp.apply(pg_temp.u(4), current_setting('t.c1'), 1, 30), current_setting('t.ap')::jsonb, 'B: the same request answers the original');
select ok((pg_temp.apply(pg_temp.u(4), current_setting('t.c1'), 1, 31)::text) like '%already decided%', 'B: a credit note is applied once');
select is((select count(*)::int from public.ledger_entries), (select ledger::int from seed_counts), 'B: and no member-account row was written');

-- ── C: paying what remains ─────────────────────────────────────────────
select set_config('t.pay', pg_temp.paysup(pg_temp.u(1), current_setting('t.ob'), 12000, 2, 40)::text, true);
select is(current_setting('t.pay')::jsonb #>> '{obligation,remaining_cents}', '0', 'C: paying 120.00 settles the payable');
select ok((pg_temp.paysup(pg_temp.u(1), current_setting('t.ob'), 1, 3, 41)::text) like '%exceeds what remains%', 'C: nothing more can be paid');

-- ── D: what a credit is not ────────────────────────────────────────────
select ok((pg_temp.as_json(pg_temp.u(1), format('select public.reverse_purchase_allocation_v1(%L, %L, 3, ''wrong'', %L)',
  current_setting('t.a'), (current_setting('t.ap')::jsonb ->> 'allocation_id')::uuid, pg_temp.rq(42)))::text) like '%only a payment can be reversed%',
  'D: a credit is not reversed as a payment');
select ok(pg_temp.owner_err(format('update public.purchase_documents set category = ''x'' where id = %L', current_setting('t.c1'))) like '%frozen%',
  'D: an applied credit note is frozen');
select ok(pg_temp.owner_err(format($q$insert into public.purchase_settlement_allocations
  (workspace_id, obligation_id, kind, amount_cents, credit_document_id, request_id, actor_member_id)
  values (%L, %L, 'credit', 100, %L, gen_random_uuid(), %L)$q$, current_setting('t.a'), current_setting('t.ob'), current_setting('t.c1'), pg_temp.mem(4, 't.a')))
  like '%never more than its amount%', 'D: a credit note settles never more than its amount in all, even for an owner of the table');
select ok(pg_temp.owner_err(format($q$insert into public.purchase_settlement_allocations
  (workspace_id, obligation_id, kind, amount_cents, request_id, actor_member_id)
  values (%L, %L, 'credit', 100, gen_random_uuid(), %L)$q$, current_setting('t.a'), current_setting('t.ob'), pg_temp.mem(4, 't.a')))
  like '%source_check%', 'D: a credit without its document is refused by the table');

-- ── E: a held, a paid and a partly paid bill ──────────────────────────
-- 793.43 billed (net 752.07 at 5.5 %), 97.59 credited (net 92.50); the order's accepted goods come to 659.57
create function pg_temp.goods(p_ref text, p_net int, p_tax int, p_original text default null) returns text language sql as $$
  select (pg_temp.bill(p_ref, p_net + p_tax)::jsonb || jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('description', 'Coffee',
            'gross_cents', p_net + p_tax, 'net_cents', p_net, 'tax_cents', p_tax, 'tax_rate_percent', 5.5)))
          || case when p_original is null then '{}'::jsonb else jsonb_build_object('kind', 'credit_note', 'original_document_id', p_original) end)::text;
$$;
-- the bill [p_ref] sent by the owner and approved by the admin, of the order [p_order] when one is named: its obligation
create function pg_temp.billed(p_ref text, p_req int, p_order uuid default null) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.draft(pg_temp.goods(p_ref, 75207, 4136), p_req);
  if p_order is not null then update public.purchase_documents set purchase_order_id = p_order where id = v::uuid; end if;
  perform pg_temp.call(pg_temp.u(1), format('select public.submit_purchase_v1(%L, %L, 1, %L)', current_setting('t.a'), v, pg_temp.rq(p_req + 1)));
  perform pg_temp.decide(pg_temp.u(4), v, (select revision from public.purchase_documents where id = v::uuid), true, '', p_req + 2);
  return v;
end;
$$;
create function pg_temp.ob(p_bill text) returns public.purchase_obligations language sql as $$
  select o from public.purchase_obligations o where o.purchase_id = p_bill::uuid;
$$;
create function pg_temp.credited(p_user int, p_ref text, p_bill text, p_req int) returns jsonb language plpgsql as $$
begin
  return pg_temp.apply(pg_temp.u(p_user), pg_temp.draft(pg_temp.goods(p_ref, 9250, 509, p_bill), p_req), 1, p_req + 1);
end;
$$;
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id)
values ('00000000-0000-4000-8000-0000257600c1', current_setting('t.a')::uuid, 2026, 2, '00000000-0000-4000-8000-0000257600a1', 'draft', 'EUR', pg_temp.mem(1, 't.a'));
insert into public.purchase_order_lines (workspace_id, order_id, line_no, description, quantity, unit_price_cents, received_quantity)
values (current_setting('t.a')::uuid, '00000000-0000-4000-8000-0000257600c1', 1, 'Coffee', 1, 65957, 1);
update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id = '00000000-0000-4000-8000-0000257600c1';

select set_config('t.held', pg_temp.billed('H-1', 100, '00000000-0000-4000-8000-0000257600c1'), true);
select is((select concat_ws('/', state, hold_reason, hold_expected_cents) from pg_temp.ob(current_setting('t.held'))), 'held/variance/65957', 'E: the bill of rejected goods is held');
select set_config('t.r', pg_temp.credited(4, 'AV-H', current_setting('t.held'), 110)::text, true);
select is(concat_ws('/', current_setting('t.r')::jsonb #>> '{obligation,state}', current_setting('t.r')::jsonb #>> '{obligation,remaining_cents}', current_setting('t.r')::jsonb ->> 'hold_ended'), 'open/69584/true',
  'E: the note of 97.59 ends the hold and 695.84 is owed');
select is((select string_agg(concat_ws('/', e.payload ->> 'reference', e.payload ->> 'credit_reference', e.payload ->> 'amount_cents'), ',') from public.events e
            where e.workspace_id = current_setting('t.a')::uuid and e.type = 'purchase_hold_ended'), 'H-1/AV-H/9759', 'E: one event says that the note ended the hold');

select is((select concat_ws('/', coalesce(released_by_member_id::text, 'nobody'), coalesce(released_at::text, 'never'), release_reason) from pg_temp.ob(current_setting('t.held'))), 'nobody/never/',
  'E: nobody released it, the comparison ended the hold');

-- the owner captured both bills; the admin captures the notes and the owner applies them
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id)
select ('00000000-0000-4000-8000-0000257600c' || n)::uuid, current_setting('t.a')::uuid, 2026, 10 + n, '00000000-0000-4000-8000-0000257600a1', 'draft', 'EUR', pg_temp.mem(1, 't.a') from generate_series(2, 3) n;
insert into public.purchase_order_lines (workspace_id, order_id, line_no, description, quantity, unit_price_cents, received_quantity)
select current_setting('t.a')::uuid, ('00000000-0000-4000-8000-0000257600c' || n)::uuid, 1, 'Coffee', 1, 65957, 1 from generate_series(2, 3) n;
update public.purchase_orders set state = 'sent', sent_at = now(), sent_via = 'print' where id in ('00000000-0000-4000-8000-0000257600c2', '00000000-0000-4000-8000-0000257600c3');
-- a note whose capturer is the admin, set by the table's owner because the admin of this fixture captures no bills
create function pg_temp.by_admin(p_ref text, p_net int, p_tax int, p_bill text, p_req int) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.draft(pg_temp.goods(p_ref, p_net, p_tax, p_bill), p_req);
  update public.purchase_documents set submitter_member_id = pg_temp.mem(4, 't.a') where id = v::uuid;
  return v;
end;
$$;
select set_config('t.h2', pg_temp.billed('H-2', 180, '00000000-0000-4000-8000-0000257600c2'), true);
select set_config('t.h3', pg_temp.billed('H-3', 185, '00000000-0000-4000-8000-0000257600c3'), true);
select is((pg_temp.ob(current_setting('t.h2'))).state || '/' || (pg_temp.ob(current_setting('t.h3'))).state, 'held/held', 'E: two more bills of the owner are held');
select set_config('t.r', pg_temp.apply(pg_temp.u(1), pg_temp.by_admin('AV-H2', 9250, 509, current_setting('t.h2'), 190), 1, 191)::text, true);
select is(concat_ws('/', current_setting('t.r')::jsonb #>> '{obligation,state}', current_setting('t.r')::jsonb ->> 'hold_ended'), 'open/true',
  'E: who captured the bill applies another person''s note, and the hold ends when the amounts agree');
select set_config('t.r', pg_temp.apply(pg_temp.u(1), pg_temp.by_admin('AV-H3', 5000, 275, current_setting('t.h3'), 192), 1, 193)::text, true);
select is(concat_ws('/', current_setting('t.r')::jsonb #>> '{obligation,state}', current_setting('t.r')::jsonb ->> 'hold_ended'), 'held/false', 'E: it stays when they do not agree');
select ok(pg_temp.as_json(pg_temp.u(1), format('select public.release_purchase_hold_v1(%L, %L, %s, ''agreed by phone'', %L)', current_setting('t.a'),
  (pg_temp.ob(current_setting('t.h3'))).id, (pg_temp.ob(current_setting('t.h3'))).revision, pg_temp.rq(194)))::text like '%another person releases a bill you submitted%',
  'E: and that person still does not release it');

select set_config('t.paid', pg_temp.billed('P-1', 120), true);
select is(pg_temp.paysup(pg_temp.u(1), (pg_temp.ob(current_setting('t.paid'))).id::text, 79343, 1, 125) #>> '{obligation,remaining_cents}', '0', 'E: a second bill is paid in full');
select set_config('t.r', pg_temp.credited(4, 'AV-P1', current_setting('t.paid'), 130)::text, true);
select is(concat_ws('/', current_setting('t.r')::jsonb ->> 'state', current_setting('t.r')::jsonb ->> 'allocation_id', current_setting('t.r')::jsonb #>> '{credit,applied_cents}', current_setting('t.r')::jsonb #>> '{credit,owed_cents}',
  current_setting('t.r')::jsonb #>> '{credit,left_cents}', current_setting('t.r')::jsonb #>> '{obligation,remaining_cents}'), 'approved/0/9759/9759/0', 'E: the supplier owes us the 97.59 of its note');

select set_config('t.part', pg_temp.billed('T-1', 140), true);
select is(pg_temp.paysup(pg_temp.u(1), (pg_temp.ob(current_setting('t.part'))).id::text, 75000, 1, 145) #>> '{obligation,remaining_cents}', '4343', 'E: a third bill is paid but for 43.43');
select set_config('t.r', pg_temp.credited(4, 'AV-T', current_setting('t.part'), 150)::text, true);
select is(concat_ws('/', current_setting('t.r')::jsonb #>> '{credit,applied_cents}', current_setting('t.r')::jsonb #>> '{credit,owed_cents}', current_setting('t.r')::jsonb #>> '{obligation,remaining_cents}'), '4343/5416/0',
  'E: 43.43 settles the bill and 54.16 is owed to us');

select set_config('t.own', pg_temp.billed('O-1', 160), true);
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', current_setting('t.a')::uuid, 'purchase.single_approval_below_units', '50');
select set_config('t.ownnote', pg_temp.draft(pg_temp.goods('AV-O', 9250, 509, current_setting('t.own')), 170), true);
select ok(pg_temp.apply(pg_temp.u(1), current_setting('t.ownnote'), 1, 171)::text like '%another person must apply%', 'E: a note of one''s own above the limit waits for another person');
update public.setting_values set value = '100' where workspace_id = current_setting('t.a')::uuid and key = 'purchase.single_approval_below_units';
select is(pg_temp.apply(pg_temp.u(1), current_setting('t.ownnote'), 1, 172) #>> '{obligation,remaining_cents}', '69584', 'E: below the limit one person applies it');
select ok(pg_temp.apply(pg_temp.u(4), pg_temp.draft(pg_temp.goods('AV-O2', 71000, 3905, current_setting('t.own')), 173), 1, 174)::text like '%larger than its bill%',
  'E: a note that is larger than its bill together with the note before it is refused');
select ok(pg_temp.as_err(pg_temp.u(1), 'update public.purchase_supplier_credits set amount_cents = 1') like '%permission denied%', 'E: what a supplier owes is written by no one directly');

select * from finish();
rollback;
