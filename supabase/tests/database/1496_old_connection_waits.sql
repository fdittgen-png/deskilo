-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An accounting-connect that was not updated yet meets the entries of the till. It cannot send them whole, so it is told
-- to leave them: nothing of them goes out, the reason stands on the delivery, and the updated one sends them later.
-- Every invoice is of 100.00. Two sites with a connection each; September is filed, its payments as one sum per invoice.
begin;
select plan(32);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001493' || lpad(n::text, 4, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@oldconnect.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(101),'Utrecht','DE','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true,"invoicing":true,"accountingBook":true,"accountingConnectors":true,"counterReceipts":true,"counterTillSessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values
 (pg_temp.u(301),pg_temp.u(101),'Centrum','DE',true), (pg_temp.u(302),pg_temp.u(101),'Haven','DE',false);
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
select pg_temp.u(s * 100 + n), pg_temp.u(101), pg_temp.u(300 + s), code, code, kind, true
  from (values (1,'1000','asset'),(2,'1361','asset'),(3,'1360','asset'),(4,'1400','asset'),(5,'8400','income'),(6,'1200','asset')) a(n, code, kind), generate_series(1, 2) s;
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
select pg_temp.u(101), pg_temp.u(300 + s), role, pg_temp.u(s * 100 + n), '2020-01-01'
  from (values ('cash',1),('card_receipts',2),('clearing',3),('customers',4),('revenue',5),('bank',6)) m(role, n), generate_series(1, 2) s;
insert into public.accounting_connections(id, workspace_id, issuer_site_id, target_id, auth_kind, remote_tenant_id, display_name, status, connected_at)
select pg_temp.u(400 + s), pg_temp.u(101), pg_temp.u(300 + s), 'pennylane_api', 'token', '81234567' || s, 'Books ' || s, 'connected', now() from generate_series(1, 2) s;

create function pg_temp.invoice(p_id int, p_number text, p_site int default 301, p_kind text default 'full', p_cents int default 10000, p_settles jsonb default null) returns void language sql as $$
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                              workspace_name, issuer_name, signature, issued_at, site_id, kind, settles)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(201), pg_temp.u(201), p_number, 'Course', '[]', p_cents, 'EUR', 'C', 'Utrecht', 'O', 'sig',
          '2026-08-20 10:00+02', pg_temp.u(p_site), p_kind, p_settles) $$;
-- a payment of an invoice: over the bank, through a provider (stripe), or at the till with these tenders
create function pg_temp.pay(p_id int, p_invoice int, p_at timestamptz, p_cents int, p_way text, p_tenders jsonb default null) returns void language plpgsql as $$
begin
  insert into public.ledger_entries(id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, created_at)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(201), 'credit', 'payment', p_cents, 'P' || p_id, to_char(p_at, 'YYYY-MM'), (p_at at time zone 'Europe/Amsterdam')::date, p_at);
  insert into public.invoice_matches(workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name, matched_at)
  values (pg_temp.u(101), pg_temp.u(p_invoice), p_cents, 'under_accepted', '', 'confirmed', pg_temp.u(p_id), 'O', p_at)
  on conflict (invoice_id) do update set paid_cents = invoice_matches.paid_cents + excluded.paid_cents, matched_at = excluded.matched_at;
  insert into public.invoice_match_payments(workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, matched_at, booked_at)
  values (pg_temp.u(101), pg_temp.u(p_invoice), pg_temp.u(p_id), p_cents, 'under_accepted', '', 'O', p_at, p_at);
  if p_way = 'stripe' then
    insert into public.payment_intents(workspace_id, member_id, provider, order_id, period, amount_cents, currency, reference, status, ledger_entry_id)
    values (pg_temp.u(101), pg_temp.u(201), 'stripe', 'order-' || p_id, to_char(p_at, 'YYYY-MM'), p_cents, 'EUR', 'PAY-' || p_id, 'captured', pg_temp.u(p_id));
  elsif p_way = 'till' then
    insert into public.counter_receipts(id, workspace_id, state, kind, currency, number, frozen, total_minor, tax_minor, operation_id, finalized_at, source_kind, source_ref)
    values (pg_temp.u(p_id + 1000), pg_temp.u(101), 'finalized', 'payment', 'EUR', 'R' || p_id, jsonb_build_object('settles', jsonb_build_object('ledger_id', pg_temp.u(p_id))),
            p_cents, 0, (select o.id from public.counter_country_operations o order by o.id limit 1), p_at, 'invoice', pg_temp.u(p_invoice)::text);
    insert into public.counter_tenders(workspace_id, receipt_id, part, kind, amount_minor, provider_key, state, request_id)
    select pg_temp.u(101), pg_temp.u(p_id + 1000), n, t->>0, (t->>1)::bigint, t->>2, 'accepted', gen_random_uuid()
      from jsonb_array_elements(p_tenders) with ordinality x(t, n);
  end if;
end $$;
-- a call of the function: old says nothing about itself, new says it sends a payment whole. The outcome, or the refusal.
create function pg_temp.say(p_who text, p_kind text, p_number text, p_day date, p_doc int, p_status text default 'generated', p_remote jsonb default '{}',
                            p_conn int default 401) returns text language plpgsql as $$
begin
  return public.record_accounting_delivery(pg_temp.u(p_conn), p_kind, pg_temp.u(p_doc), p_day, p_number, date_trunc('month', p_day)::date,
           (date_trunc('month', p_day) + interval '1 month - 1 day')::date, repeat('a', 64), p_status,
           p_remote || case p_who when 'new' then '{"payment_accounts": true}'::jsonb else '{}' end, '', 0) ->> 'outcome';
exception when others then return sqlstate;
end $$;
create function pg_temp.row_of(p_doc int) returns text language sql as $$
  select status || ' ' || attempts || case when error like 'This entry waits until the server part of this connection (accounting-connect) has been updated. Nothing was sent.%[older_accounting_connect]' then ' waits'
                       when error <> '' then ' ' || error else '' end from public.accounting_deliveries where document_id = pg_temp.u(p_doc) $$;

select pg_temp.invoice(501, 'F-BANK'), pg_temp.invoice(502, 'F-CASH'), pg_temp.invoice(503, 'F-CARD'), pg_temp.invoice(504, 'F-SPLIT'), pg_temp.invoice(505, 'F-STRIPE'),
       pg_temp.invoice(506, 'F-DAYS'), pg_temp.invoice(507, 'F-DOUBT'), pg_temp.invoice(508, 'F-HAVEN', 302), pg_temp.invoice(509, 'F-SUM'), pg_temp.invoice(510, 'F-FILED');
select pg_temp.invoice(513, 'S-1', 301, 'settlement', 20000, jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(511), 'total_cents', 10000), jsonb_build_object('invoice_id', pg_temp.u(512), 'total_cents', 10000)));
select pg_temp.invoice(511, 'F-ONE'), pg_temp.invoice(512, 'F-TWO');
update public.invoices set settled_by_invoice_id = pg_temp.u(513) where id in (pg_temp.u(511), pg_temp.u(512));
select pg_temp.pay(601, 501, '2026-11-05 10:00+01', 10000, 'bank');
select pg_temp.pay(602, 502, '2026-11-05 10:00+01', 10000, 'till', '[["cash", 10000]]');
select pg_temp.pay(603, 503, '2026-11-05 10:00+01', 10000, 'till', '[["card", 10000, "AB23CD"]]');
select pg_temp.pay(604, 504, '2026-11-05 10:00+01', 10000, 'till', '[["cash", 4000], ["card", 6000]]');
select pg_temp.pay(605, 505, '2026-11-05 10:00+01', 10000, 'stripe');
select pg_temp.pay(606, 506, '2026-11-03 10:00+01', 4000, 'bank'), pg_temp.pay(607, 506, '2026-11-05 10:00+01', 6000, 'till', '[["cash", 6000]]');
select pg_temp.pay(608, 507, '2026-11-05 10:00+01', 4000, 'bank'), pg_temp.pay(609, 507, '2026-11-05 11:00+01', 6000, 'till', '[["cash", 6000]]');
select pg_temp.pay(610, 508, '2026-11-05 10:00+01', 10000, 'till', '[["cash", 10000]]');
select pg_temp.pay(611, 509, '2026-09-05 10:00+02', 4000, 'stripe'), pg_temp.pay(612, 509, '2026-09-10 10:00+02', 6000, 'bank');
select pg_temp.pay(613, 510, '2026-09-12 10:00+02', 10000, 'till', '[["cash", 10000]]');
select pg_temp.pay(614, 513, '2026-11-06 10:00+01', 20000, 'till', '[["cash", 20000]]');
insert into public.book_periods(workspace_id, period_from, period_to, closed_at, reason, till_left_out, receipts_summed)
values (pg_temp.u(101), '2026-09-01', '2026-09-30', '2026-10-02', 'owner', true, true);
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- an entry of the books: number, day, and where its money lies
create temp table entries as
select p->>'document_number' as number, (p->>'date')::date as day,
       (select string_agg(distinct l->>'role', '+' order by l->>'role') from jsonb_array_elements(p->'lines') l where l->>'role' <> 'customers') as money
  from generate_series(301, 302) s, unnest(array['2026-09-01', '2026-11-01']::date[]) m,
       jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(s), m, (m + interval '1 month - 1 day')::date)->'postings') p
 where p->>'kind' = 'receipt' and p->>'document_number' not like 'S-%';
select is((select string_agg(distinct number || ' ' || day || ' ' || money, ', ') from entries),
  'F-BANK 2026-11-05 bank, F-CARD 2026-11-05 card_receipts, F-CASH 2026-11-05 cash, F-DAYS 2026-11-03 bank, F-DAYS 2026-11-05 cash, F-DOUBT 2026-11-05 bank, F-DOUBT 2026-11-05 cash,'
  || ' F-FILED 2026-09-12 bank, F-HAVEN 2026-11-05 cash, F-ONE 2026-11-06 cash, F-SPLIT 2026-11-05 card_receipts+cash, F-STRIPE 2026-11-05 clearing, F-SUM 2026-09-10 bank+clearing, F-TWO 2026-11-06 cash',
  'the books: what the function is asked about');
select is((select string_agg(distinct number || ' ' || day, ', ') from entries e
            where public.accounting_entry_off_bank(pg_temp.u(101), 'receipt', number, day) <> (money <> 'bank')), 'F-DOUBT 2026-11-05',
  'what is held back is what the books put elsewhere than on the bank, and a day that holds both');

select is(pg_temp.say('old', k, 'Z1', '2026-11-05', 700 + n::int) || ' ' || pg_temp.row_of(700 + n::int), 'in_flight failed 1 waits', k || ' waits for the updated function')
  from unnest(array['till_day', 'till_correction', 'till_refund', 'till_payment', 'till_payment_reversed']) with ordinality x(k, n);
select is(pg_temp.say('old', 'receipt', number, day, doc) || ' ' || pg_temp.row_of(doc), 'in_flight failed 1 waits', 'an invoice paid ' || told || ' waits')
  from (values ('F-CASH', date '2026-11-05', 711, 'in cash'), ('F-CARD', '2026-11-05', 712, 'by card at the till'), ('F-SPLIT', '2026-11-05', 713, 'in both'),
               ('F-STRIPE', '2026-11-05', 714, 'through a provider'), ('F-DAYS', '2026-11-05', 715, 'in cash after a transfer'), ('F-DOUBT', '2026-11-05', 716, 'in two ways on one day'),
               ('F-TWO', '2026-11-06', 717, 'in cash with others'), ('F-SUM', '2026-09-10', 718, 'in one sum with a provider')) v(number, day, doc, told);
select is(pg_temp.say('old', 'receipt', 'F-HAVEN', '2026-11-05', 719, p_conn => 402) || ' ' || pg_temp.row_of(719), 'in_flight failed 1 waits', 'the invoice of another site waits at its own connection');
select is(pg_temp.say('old', kind, number, day, doc) || ' ' || pg_temp.row_of(doc) || ' ' || pg_temp.say('old', kind, number, day, doc, 'sent') || ' '
          || pg_temp.say('old', kind, number, day, doc, 'acknowledged', '{"id": "7"}'), 'created generated 1 updated updated', told || ' goes out as before')
  from (values ('receipt', 'F-BANK', date '2026-11-05', 721, 'a payment on the bank'), ('receipt', 'F-DAYS', '2026-11-03', 722, 'a transfer before the cash'),
               ('receipt', 'F-FILED', '2026-09-12', 723, 'cash that was filed on the bank'), ('provider_payout', 'PO-1', '2026-11-05', 724, 'a payout'),
               ('invoice', 'F-CASH', '2026-08-20', 725, 'the invoice itself')) v(kind, number, day, doc, told);

select is(pg_temp.say('old', 'receipt', 'F-CASH', '2026-11-05', 731, s, r), 'DKA03', 'an old function that says ' || s || ' is refused')
  from (values ('sent', '{}'::jsonb), ('acknowledged', '{"id": "8"}'), ('conflict', '{}'), ('failed', '{}')) v(s, r);
select is(pg_temp.row_of(731), null, 'and leaves no delivery');

-- the updated function, after the old one was told to wait
select is(pg_temp.say('new', 'receipt', 'F-CASH', '2026-11-05', 711) || ' ' || pg_temp.say('new', 'receipt', 'F-CASH', '2026-11-05', 711, 'sent') || ' ' || pg_temp.row_of(711),
  'existing updated sent 1', 'the updated function takes the waiting entry up, and its first send is the first');
select is(pg_temp.say('old', 'receipt', 'F-CASH', '2026-11-05', 711) || ' ' || pg_temp.row_of(711), 'in_flight sent 1', 'a send whose outcome is unknown stays so');
select is(pg_temp.say('new', 'receipt', 'F-CASH', '2026-11-05', 711, 'conflict') || ' ' || pg_temp.say('old', 'receipt', 'F-CASH', '2026-11-05', 711) || ' ' || pg_temp.row_of(711),
  'updated in_flight conflict 1', 'and a conflict stays one');
select is(pg_temp.say('new', 'receipt', 'F-CASH', '2026-11-05', 711, 'acknowledged', '{"id": "9"}') || ' ' || pg_temp.say('old', 'receipt', 'F-CASH', '2026-11-05', 711) || ' ' || pg_temp.row_of(711),
  'updated unchanged acknowledged 1', 'what the target has is there for both');
select is(pg_temp.say('new', 'till_day', 'Z9', '2026-11-05', 741) || ' ' || pg_temp.say('old', 'till_day', 'Z9', '2026-11-05', 741) || ' ' || pg_temp.row_of(741),
  'created in_flight failed 1 waits', 'an entry prepared and never sent waits as well');
select is(has_function_privilege('authenticated', 'public.accounting_entry_off_bank(uuid,text,text,date)', 'execute')::text || has_function_privilege('authenticated', 'public.invoice_payments_standing(uuid,uuid[])', 'execute'),
  'falsefalse', 'nobody asks the helpers from outside');
select * from finish();
rollback;
