-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A guest pass paid at the desk (1607): the payment settles the invoice in the same step, to the cent, with VAT, without and over
-- several days; a pass not paid keeps its open invoice; a repeated request adds nothing; a payment that waits for a second person
-- settles the invoice when it is approved; a payment that cannot settle it leaves no half sale.
begin;
select plan(33);

create or replace function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000005946' || p)::uuid
$$;
create or replace function pg_temp.ws() returns uuid language sql as $$ select pg_temp.u('00') $$;
create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;
-- a local day three days ahead and more, at the given hour of the space (Paris)
create or replace function pg_temp.at(p_day int, p_hour int) returns timestamptz language sql as $$
  select (((now() at time zone 'Europe/Paris')::date + 3 + p_day)::timestamp + make_interval(hours => p_hour)) at time zone 'Europe/Paris'
$$;
-- one sale of the owner, kept under its request
create or replace function pg_temp.sell(p_req text, p_offer text, p_day int, p_paid boolean, p_days int default 1)
returns void language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  perform set_config('deskilo.pd.' || p_req, public.sell_guest_pass(pg_temp.ws(), current_setting('deskilo.pd.' || p_offer)::uuid,
    '{"first_name":"Gina","last_name":"Guest"}', pg_temp.u('5e'), pg_temp.at(p_day, 9), pg_temp.at(p_day, 18),
    pg_temp.u(p_req), p_paid, 'cash', p_days)::text, true);
  reset role;
end;
$$;
create or replace function pg_temp.got(p_req text, p_key text) returns text language sql as $$
  select current_setting('deskilo.pd.' || p_req)::jsonb ->> p_key
$$;
-- "due on the invoice, left of the payment, status of the match": 0, 0 and confirmed is a settled sale
create or replace function pg_temp.state(p_req text) returns text language sql as $$
  select concat_ws(' ',
    public.invoice_still_due_cents(pg_temp.got(p_req, 'invoice_id')::uuid),
    coalesce((select (l.amount_cents - public.payment_used_cents(l.id))::text from public.ledger_entries l
               where l.event_id = pg_temp.got(p_req, 'payment_event_id')::uuid and l.category = 'payment'), 'no credit'),
    coalesce((select m.status from public.invoice_matches m where m.invoice_id = pg_temp.got(p_req, 'invoice_id')::uuid), 'no match'))
$$;
-- "net + tax = total, paid" of a sale
create or replace function pg_temp.sums(p_req text) returns text language sql as $$
  select (select coalesce(sum((v ->> 'net_cents')::int), 0) from jsonb_array_elements(i.vat_totals) v) || ' + '
      || (select coalesce(sum((v ->> 'vat_cents')::int), 0) from jsonb_array_elements(i.vat_totals) v) || ' = ' || i.total_cents
      || ', ' || (e.payload ->> 'amount_cents')
    from public.invoices i, public.events e
   where i.id = pg_temp.got(p_req, 'invoice_id')::uuid and e.id = pg_temp.got(p_req, 'payment_event_id')::uuid
$$;
-- everything a sale writes, counted
create or replace function pg_temp.written() returns text language sql as $$
  select concat_ws(' ',
    (select count(*) from public.guest_passes where workspace_id = pg_temp.ws()),
    (select count(*) from public.members where workspace_id = pg_temp.ws()),
    (select count(*) from public.reservations where workspace_id = pg_temp.ws()),
    (select count(*) from public.invoices where workspace_id = pg_temp.ws()),
    (select count(*) from public.ledger_entries where workspace_id = pg_temp.ws()),
    (select count(*) from public.events where workspace_id = pg_temp.ws()),
    (select count(*) from public.invoice_match_payments where workspace_id = pg_temp.ws()))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@paid-at-the-desk.test', '', now(), now(), now()
  from unnest(array['a1', 'a2']) s;
insert into public.workspaces(id, name, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime,
                              vat_id, feature_flags, booking_rules)
values (pg_temp.ws(), 'Paid at the desk', 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), '1 rue du Pass', 'Pézenas', '34120',
        'vat_registered', 'FR12345678901', '{"invoicing":true,"guestPasses":true}',
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.ws();
insert into public.members(id, workspace_id, user_id, is_owner, is_admin, joined_at)
values (pg_temp.u('b1'), pg_temp.ws(), pg_temp.u('a1'), true, true, '2026-01-01');
insert into public.vat_rates(id, workspace_id, label, percent, is_default, category, exemption_reason)
values (pg_temp.u('20'), pg_temp.ws(), 'Standard', 20, true, 'S', ''), (pg_temp.u('10'), pg_temp.ws(), 'None', 0, false, 'E', 'Exonération de TVA');
insert into public.levels (id, workspace_id, name) values (pg_temp.u('1e'), pg_temp.ws(), 'Ground');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h)
values (pg_temp.u('0f'), pg_temp.ws(), pg_temp.u('1e'), 'Open space', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u('de'), pg_temp.ws(), pg_temp.u('0f'), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u('5e'), pg_temp.ws(), pg_temp.u('de'), 1, 1);
select pg_temp.act_as(pg_temp.u('a1'));
select set_config('deskilo.pd.with', public.save_guest_pass_offer(pg_temp.ws(), null, 'Day pass', 'day', 2399, pg_temp.u('20'), true)::text, true);
select set_config('deskilo.pd.without', public.save_guest_pass_offer(pg_temp.ws(), null, 'Day pass, no tax', 'day', 1000, pg_temp.u('10'), true)::text, true);
reset role;

-- 1-5. one day with VAT, paid: nothing due, nothing left, one match, settled
select pg_temp.sell('c1', 'with', 0, true);
select is(pg_temp.state('c1'), '0 0 confirmed', 'a pass paid at the desk: nothing is due, nothing of the payment is left to match');
select ok(public.invoice_settled_by_payment(pg_temp.got('c1', 'invoice_id')::uuid), 'its invoice is settled by the payment');
select is(pg_temp.sums('c1'), '1999 + 400 = 2399, 2399', 'the payment is the invoice with its VAT, to the cent');
select is((select count(*)::int from public.invoice_match_payments where invoice_id = pg_temp.got('c1', 'invoice_id')::uuid), 1, 'by one match');
select is((select p.resolution from public.invoice_match_payments p where p.invoice_id = pg_temp.got('c1', 'invoice_id')::uuid), 'exact',
  'which covers it whole');

-- 6-7. without VAT
select pg_temp.sell('c2', 'without', 1, true);
select is(pg_temp.state('c2'), '0 0 confirmed', 'a pass without VAT is settled too');
select is(pg_temp.sums('c2'), '1000 + 0 = 1000, 1000', 'for its price');

-- 8-10. three days with VAT
select pg_temp.sell('c3', 'with', 2, true, 3);
select is(pg_temp.state('c3'), '0 0 confirmed', 'a pass of three days is settled');
select is(pg_temp.sums('c3'), '5998 + 1199 = 7197, 7197', 'three times its price, the VAT once over the whole');
select is((select count(*)::int from public.reservations where member_id = pg_temp.got('c3', 'member_id')::uuid), 3, 'with its three bookings');

-- 11-13. not paid: as before
select pg_temp.sell('c4', 'with', 5, false);
select is(pg_temp.state('c4'), '2399 no credit no match', 'a pass not paid keeps its open invoice');
select is(pg_temp.got('c4', 'payment_event_id'), null, 'and records no payment');
select is((select count(*)::int from public.events e where e.subject_member_id = pg_temp.got('c4', 'member_id')::uuid
            and e.type in ('payment', 'invoice_payment')), 0, 'nothing waits either');

-- 14-16. the same request again
select set_config('deskilo.pd.before', pg_temp.written(), true), set_config('deskilo.pd.first', current_setting('deskilo.pd.c1'), true);
select pg_temp.sell('c1', 'with', 0, true);
select is(pg_temp.got('c1', 'replayed'), 'true', 'the same request is answered as a repeat');
select is(current_setting('deskilo.pd.c1')::jsonb - 'replayed', current_setting('deskilo.pd.first')::jsonb - 'replayed', 'with the first sale');
select is(pg_temp.written(), current_setting('deskilo.pd.before'), 'and writes nothing');

-- 17-20. the payment cannot settle the invoice: no half sale
create function pg_temp.no_match() returns trigger language plpgsql as $$ begin raise exception 'no match today' using errcode = 'DKB02'; end $$;
create trigger no_match before insert on public.invoice_match_payments for each row execute function pg_temp.no_match();
select throws_ok($$ select pg_temp.sell('c5', 'with', 6, true) $$, 'DKB02', 'no match today',
  'a payment that cannot settle the invoice refuses the sale');
reset role;
select is(pg_temp.written(), current_setting('deskilo.pd.before'), 'and leaves no guest, no booking, no invoice and no payment');
drop trigger no_match on public.invoice_match_payments;
select pg_temp.sell('c5', 'with', 6, true);
select is(pg_temp.got('c5', 'replayed'), 'false', 'the same request sells once the payment can settle it');
select is(pg_temp.state('c5'), '0 0 confirmed', 'and the invoice is settled');

-- 21-25. a second person decides the payments of the business
insert into public.members(id, workspace_id, user_id, is_admin, joined_at)
values (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), true, '2026-01-01');
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values (pg_temp.ws(), 'payment', 1, true);
-- a business that only practises decides alone: this one works for real
update public.workspaces set environment = 'prod' where id = pg_temp.ws();
select pg_temp.sell('c6', 'with', 7, true);
select is(pg_temp.state('c6'), '2399 no credit no match', 'a payment that waits for a second person settles nothing yet');
select is((select e.status || ' ' || (e.payload -> 'claim' -> 0 ->> 'invoice_id') from public.events e
            where e.id = pg_temp.got('c6', 'payment_event_id')::uuid), 'pending ' || pg_temp.got('c6', 'invoice_id'),
  'it names the invoice it is for');
select pg_temp.act_as(pg_temp.u('a2'));
select lives_ok(format('select public.respond_to_event(%L, true)', pg_temp.got('c6', 'payment_event_id')), 'the second person approves it');
reset role;
select is(pg_temp.state('c6'), '0 0 confirmed', 'then the invoice is settled, with nothing to match by hand');
select is((select count(*)::int from public.invoice_match_payments where invoice_id = pg_temp.got('c6', 'invoice_id')::uuid), 1, 'once');

-- 26-33. who sells a paid pass: whoever issues the invoices and books for others, and nobody else
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u('a3'), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'a3@paid-at-the-desk.test', '', now(), now(), now());
insert into public.members(id, workspace_id, user_id, joined_at) values (pg_temp.u('b3'), pg_temp.ws(), pg_temp.u('a3'), '2026-01-01');
delete from public.validation_policies where workspace_id = pg_temp.ws();
create function pg_temp.try_sale(p_req text, p_day int) returns text language sql as $$
  select public.sell_guest_pass(pg_temp.ws(), current_setting('deskilo.pd.with')::uuid, '{"first_name":"Gina","last_name":"Guest"}',
    pg_temp.u('5e'), pg_temp.at(p_day, 9), pg_temp.at(p_day, 18), case when p_req is null then null else pg_temp.u(p_req) end, true, 'cash', 1)::text
$$;
grant execute on function pg_temp.try_sale(text, int) to authenticated;
update public.workspaces set role_permissions = '{"member": ["manageReservations", "manageBilling", "viewFinances"]}' where id = pg_temp.ws();
select pg_temp.act_as(pg_temp.u('a3'));
select throws_ok($$ select pg_temp.try_sale('c7', 8) $$, '42501', 'not allowed to sell a guest pass',
  'somebody who keeps the payments but issues no invoices sells no pass, as before');
reset role;
update public.workspaces set role_permissions = '{"member": ["manageReservations", "issueInvoices"]}' where id = pg_temp.ws();
select pg_temp.act_as(pg_temp.u('a3'));
select lives_ok($$ select set_config('deskilo.pd.c7', pg_temp.try_sale('c7', 8), true) $$,
  'somebody who issues invoices sells a paid pass without being an administrator, as before');
reset role;
select is(pg_temp.state('c7'), '0 0 confirmed', 'and its invoice is settled');
select pg_temp.act_as(pg_temp.u('a3'));
select lives_ok($$ select set_config('deskilo.pd.c7', pg_temp.try_sale('c7', 8), true) $$, 'sent again after a lost answer, it is answered');
reset role;
select is(pg_temp.got('c7', 'replayed'), 'true', 'as a repeat');
select is((select concat_ws(' ', (select count(*) from public.guest_passes p where p.client_request_id = pg_temp.u('c7')),
                            (select count(*) from public.invoices i where i.member_id = pg_temp.got('c7', 'member_id')::uuid),
                            (select count(*) from public.ledger_entries l where l.member_id = pg_temp.got('c7', 'member_id')::uuid and l.category = 'payment'))),
  '1 1 1', 'one pass, one invoice, one payment');
select pg_temp.act_as(pg_temp.u('a1'));
select throws_ok($$ select pg_temp.try_sale(null, 9) $$, 'P0001', 'a request id is required', 'a sale names its request, as before');
select set_config('request.jwt.claims', (current_setting('request.jwt.claims')::jsonb || '{"client_id":"assistant"}')::text, true);
select throws_ok($$ select pg_temp.try_sale('c8', 9) $$, 'P0001', 'guest passes are sold in the Deskilo app',
  'an assistant is answered as before');
reset role;

select * from finish();
rollback;
