-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A limit in money means the same amount in every currency and at every step of a purchase. Olga owns three businesses,
-- in euros, yen and dinars, and Marc may decide and pay there too. Every expected number is worked out by hand beside it:
-- A the approval in yen; B a foreign bill, at a rate, at the edge and without a rate; C other decimals; D the other
-- person; E what is one's own after the approval; F who pays, in the three places that ask; G the credit note; H the
-- recorder follows the value of the rate; I alone; J nobody calls the helpers. A rate counts when another member than the one who decides or pays recorded it: unless a
-- case says otherwise, Marc records the rates and Olga is measured.
begin;
select plan(75);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000496601'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@onelimit.test','',now(),now(),now()
  from unnest(array['a1','a2']) s;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc')) n(s, name) where p.id = ('00000000-0000-4000-8000-0000496601'||n.s)::uuid;
create function pg_temp.u(p text) returns uuid language sql as $$ select ('00000000-0000-4000-8000-0000496601' || p)::uuid $$;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags,vat_regime)
select pg_temp.u('b' || n), 'Limit in ' || cur, 'FR', cur, 'Europe/Paris', pg_temp.u('a1'), 'prod',
       '{"member": ["approveExpenses", "managePurchases", "recordOutgoingPayments", "issueInvoices"]}',
       '{"moneyTab":true,"services":true,"supplyExpenses":true,"purchases":true,"foreignCurrencyPurchases":true,"configurableSettings":true,"inputVat":true,"vatManagement":true,"vatDeclarations":true}',
       'vat_registered'
  from (values (1, 'EUR'), (2, 'JPY'), (3, 'KWD')) x(n, cur);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(k || n), pg_temp.u('b' || n), pg_temp.u(case k when 'c' then 'a1' else 'a2' end), k = 'c', k = 'c', 'active'
  from generate_series(1, 3) n, unnest(array['c', 'd']) k;
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code)
select pg_temp.u('f' || n), pg_temp.u('b' || n), '1', 'Atelier Plume', 'active', 'FR' from generate_series(1, 3) n;

-- the business the next steps happen in: 1 euros, 2 yen, 3 dinars
create function pg_temp.w() returns uuid language sql as $$ select pg_temp.u('b' || current_setting('t.n')) $$;
create function pg_temp.business(n int) returns void language sql as $$ select set_config('t.n', n::text, true) $$;
create function pg_temp.setting(p_key text, p_units int) returns void language sql security definer as $$
  delete from public.setting_values where workspace_id = pg_temp.w() and key = 'purchase.' || p_key;
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.w(), 'purchase.' || p_key, to_jsonb(p_units));
$$;
-- the statement p_sql asked by the person p_user
create function pg_temp.as_user(p_user text, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end;
$$;
-- what p_user is answered by p_sql, undone again: done, or the code of the refusal, with its words when it is not ours
create function pg_temp.would(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user, p_sql);
  raise exception 'done' using errcode = 'UNDO1';
exception when others then
  reset role;
  return case when sqlstate = 'UNDO1' then 'done' else sqlstate || case when sqlstate like 'DK%' then '' else ' ' || sqlerrm end end;
end;
$$;

create temp table kept (n text, k text, v uuid, primary key (n, k));
create function pg_temp.k(p text) returns uuid language sql security definer as $$ select v from kept where n = current_setting('t.n') and k = p $$;
-- the rate of p_doc, recorded by the member p_recorder: c Olga, d Marc, null nobody known; no rate when it is null
create function pg_temp.rate(p_doc uuid, p_rate numeric, p_recorder text default 'd') returns void language sql security definer as $$
  delete from public.document_exchange_rates where document_id = p_doc;
  insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source, recorded_by_member_id)
  select d.workspace_id, 'purchase', d.id, d.currency, w.currency_code, p_rate, '2026-06-01', 'manual', pg_temp.u(p_recorder || current_setting('t.n'))
    from public.purchase_documents d join public.workspaces w on w.id = d.workspace_id where d.id = p_doc and p_rate is not null;
$$;
-- a document of p_gross in the smallest unit of p_cur, recorded by the member p_by (c Olga, d Marc): a bill waits for its
-- decision, a note is a draft
create function pg_temp.doc(ref text, p_cur text, p_gross bigint, p_rate numeric default null, p_by text default 'c', p_bill text default null,
                            p_recorder text default 'd') returns void language plpgsql security definer as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
  values (pg_temp.w(), case when p_bill is null then 'bill' else 'credit_note' end, p_cur, pg_temp.u('f' || current_setting('t.n')), ref,
          case when ref like 'undated%' then null else '2026-06-01'::date end, pg_temp.u(p_by || current_setting('t.n')), 'unpaid', pg_temp.k(p_bill)) returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', p_gross)));
  perform pg_temp.rate(v, p_rate, p_recorder);
  if p_bill is null then update public.purchase_documents set state = 'pending' where id = v; end if;
  insert into kept values (current_setting('t.n'), ref, v);
end $$;
create function pg_temp.decide(ref text) returns text language sql as $$
  select format('select public.decide_purchase_v1(%L, %L, %s, true, '''', %L)', pg_temp.w(), pg_temp.k(ref),
    (select d.revision from public.purchase_documents d where d.id = pg_temp.k(ref)), gen_random_uuid());
$$;
create function pg_temp.state(p_user text, ref text) returns jsonb language sql as $$
  select pg_temp.as_user(p_user, format('select public.purchase_decision_state_v1(%L, %L)', pg_temp.w(), pg_temp.k(ref)));
$$;
-- the one answer of the approval to p_user: what the decision does, whether the list lets them approve, what the page says
create function pg_temp.approval(ref text, p_user text default 'a1') returns text language plpgsql as $$
declare v_state jsonb := pg_temp.state(p_user, ref);
begin
  return concat_ws(' ', pg_temp.would(p_user, pg_temp.decide(ref)),
    case when exists (select 1 from public.purchase_approval_eligible(pg_temp.w(), pg_temp.u(case p_user when 'a1' then 'c' else 'd' end || current_setting('t.n'))) e
                       where e.id = pg_temp.k(ref) and e.can_approve) then 'listed' else 'not listed' end,
    case when (v_state ->> 'can_approve')::boolean then 'offered' else 'not offered' end, coalesce(v_state ->> 'rule', '-'));
end;
$$;
-- the bill ref approved by p_user; its payable is kept as "ref payable"
create function pg_temp.approve(ref text, p_user text) returns void language sql as $$
  insert into kept select current_setting('t.n'), ref || ' payable', (pg_temp.as_user(p_user, pg_temp.decide(ref)) ->> 'obligation_id')::uuid;
$$;
create function pg_temp.hold(ref text) returns void language sql security definer as $$
  update public.purchase_obligations set state = 'held', hold_reason = 'variance', hold_expected_cents = 100 where id = pg_temp.k(ref || ' payable');
$$;
create function pg_temp.rev(p_ob uuid) returns int language sql security definer as $$ select revision from public.purchase_obligations where id = p_ob $$;
create function pg_temp.release(ref text) returns text language sql as $$
  select format('select public.release_purchase_hold_v1(%L, %L, %s, ''agreed'', %L)', pg_temp.w(), pg_temp.k(ref || ' payable'),
    pg_temp.rev(pg_temp.k(ref || ' payable')), gen_random_uuid());
$$;
create function pg_temp.qualify(ref text) returns text language sql as $$
  select format('select public.qualify_purchase_tax_v1(%L, %L, %L, ''[]'', ''2026-06-01'')', pg_temp.w(), gen_random_uuid(), pg_temp.k(ref));
$$;
create function pg_temp.pay(ref text) returns text language sql as $$
  select format('select public.record_supplier_payment_v1(%L, %L, 10, %s, %L, ''2026-06-02'', ''bank_transfer'', ''wire'')', pg_temp.w(),
    pg_temp.k(ref || ' payable'), pg_temp.rev(pg_temp.k(ref || ' payable')), gen_random_uuid());
$$;
create function pg_temp.use_credit(ref text, p_credit text) returns text language sql as $$
  select format('select public.use_supplier_credit_v1(%L, %L, %L, %s, 10, %L)', pg_temp.w(), pg_temp.k(p_credit), pg_temp.k(ref || ' payable'),
    pg_temp.rev(pg_temp.k(ref || ' payable')), gen_random_uuid());
$$;
create function pg_temp.apply(ref text) returns text language sql as $$
  select format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k(ref), gen_random_uuid());
$$;
-- what a payable tells Olga about her own next step on it: nothing, or the rule, or who can take it
create function pg_temp.own(p_ob uuid) returns text language plpgsql security definer as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a1'), 'role', 'authenticated')::text, true);
  select public.purchase_obligation_own(o) into v from public.purchase_obligations o where o.id = p_ob;
  return case when v is null then 'free' else coalesce(v ->> 'rule', 'waits for ' || (v -> 'who' ->> 0)) end;
end;
$$;
-- who pays the payable of ref, approved by Olga: the payment, the use of a supplier's credit, and what the payable says
create function pg_temp.payer(ref text, p_credit text) returns text language sql as $$
  select concat_ws(', ', pg_temp.would('a1', pg_temp.pay(ref)), pg_temp.would('a1', pg_temp.use_credit(ref, p_credit)), pg_temp.own(pg_temp.k(ref || ' payable')));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── A · yen, which have no smaller unit: 5,000 is 5,000 ──
select pg_temp.business(2);
select pg_temp.setting('single_approval_below_units', 5000);
do $s$ begin
  perform pg_temp.doc('Y4999', 'JPY', 4999), pg_temp.doc('Y5000', 'JPY', 5000);
end $s$;
select is(pg_temp.approval('Y4999'), 'done listed offered limit', '4,999 yen are below 5,000: decided, listed and offered');
select is(pg_temp.approval('Y5000'), 'DKX11 not listed not offered -', '5,000 yen are not, in none of the three');
do $s$ begin
  perform pg_temp.approve('Y4999', 'a2'), pg_temp.approve('Y5000', 'a2');
  perform pg_temp.hold('Y4999'), pg_temp.hold('Y5000');
end $s$;
select is(pg_temp.would('a1', pg_temp.release('Y4999')) || ', ' || pg_temp.own(pg_temp.k('Y4999 payable')), 'done, limit', 'and the release of 4,999 yen answers the same');
select is(pg_temp.would('a1', pg_temp.release('Y5000')) || ', ' || pg_temp.own(pg_temp.k('Y5000 payable')), 'DKX11, waits for Marc', 'as does the one of 5,000');

-- ── B · 100 euros, and bills in dollars ──
select pg_temp.business(1);
select pg_temp.setting('single_approval_below_units', 100);
do $s$ begin
  perform pg_temp.doc('E9999', 'EUR', 9999), pg_temp.doc('E10000', 'EUR', 10000);
  perform pg_temp.doc('over', 'USD', 10000, 1.05), pg_temp.doc('under', 'USD', 10000, 0.95), pg_temp.doc('small over', 'USD', 9600, 1.05);
  perform pg_temp.doc('edge under', 'USD', 9999, 1.00005), pg_temp.doc('edge over', 'USD', 9999, 1.0001);
  perform pg_temp.doc('no rate', 'USD', 100), pg_temp.doc('old rate', 'USD', 100);
  -- a rate into a currency the business does not keep its books in says nothing
  insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source, recorded_by_member_id)
  values (pg_temp.w(), 'purchase', pg_temp.k('old rate'), 'USD', 'CHF', 0.5, '2026-06-01', 'manual', pg_temp.u('d1'));
  perform pg_temp.doc('rate mine', 'USD', 10000, 0.95, 'c', null, 'c'), pg_temp.doc('rate nobody', 'USD', 10000, 0.95, 'c', null, null);
end $s$;
select is(pg_temp.approval('E9999'), 'done listed offered limit', '99.99 EUR are below 100');
select is(pg_temp.approval('E10000'), 'DKX11 not listed not offered -', '100.00 EUR are not');
select is(pg_temp.approval('over'), 'DKX11 not listed not offered -', '100.00 USD at 1.05 are 105.00 EUR: another person decides');
select is(pg_temp.approval('under'), 'done listed offered limit', '100.00 USD at 0.95 are 95.00 EUR: below');
select is(pg_temp.approval('small over'), 'DKX11 not listed not offered -', '96.00 USD at 1.05 are 100.80 EUR: above, though the bare number is below');
select is(pg_temp.approval('edge under'), 'done listed offered limit', '99.99 USD at 1.00005 are 99.9949995 EUR, rounded 99.99: below');
select is(pg_temp.approval('edge over'), 'DKX11 not listed not offered -', '99.99 USD at 1.0001 are 99.999999 EUR, rounded 100.00: not below');
select is(pg_temp.approval('no rate'), 'DKX11 not listed not offered -', '1.00 USD without a rate: nothing says how much it is, so another person decides');
select is(pg_temp.approval('old rate'), 'DKX11 not listed not offered -', 'so it is with a rate into another currency than the one of the business');
select is(pg_temp.approval('rate mine'), 'DKX11 not listed not offered -', 'the same 95.00 EUR at a rate Olga recorded herself: another person decides');
select is(pg_temp.approval('rate nobody'), 'DKX11 not listed not offered -', 'and at a rate nobody known recorded');
-- the person p_user records p_rate for the bill ref, with the command of its page
create function pg_temp.records(p_user text, ref text, p_rate numeric) returns text language sql as $$
  select pg_temp.as_user(p_user, format('select public.record_purchase_exchange_rate_v1(%L, %L, %s, ''2026-06-01'', ''manual'')', pg_temp.w(), pg_temp.k(ref), p_rate)) ->> 'rate';
$$;
select is(pg_temp.records('a2', 'rate mine', 0.95)::numeric || ' ' || pg_temp.approval('rate mine'), '0.95 done listed offered limit', 'once Marc records it, the rate counts for Olga');
select is(pg_temp.records('a1', 'rate mine', 0.94)::numeric || ' ' || pg_temp.approval('rate mine'), '0.94 DKX11 not listed not offered -', 'changed by Olga it stops counting for her');
select is(pg_temp.approval('rate mine', 'a2'), 'done listed offered -', 'while Marc, whose bill it is not, approves it');
select is(pg_temp.state('a1', 'rate mine') ->> 'may_set_limit', 'false', 'a higher limit would not help a bill at one''s own rate');
select is(pg_temp.state('a1', 'over') ->> 'may_set_limit', 'true', 'it would help one at the rate of another person, so the page offers it');
select is(pg_temp.state('a1', 'no rate') ->> 'may_set_limit', 'false', 'it would not help one without a rate');
create function pg_temp.refusal(p_sql text) returns jsonb language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.as_user('a1', p_sql);
  return '{}';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return jsonb_build_object('code', sqlstate, 'words', sqlerrm, 'detail', case when v_detail like '{%' then v_detail::jsonb end);
end;
$$;
select is(pg_temp.refusal(pg_temp.decide('no rate')), '{"code": "DKX11", "words": "another person must decide a purchase you submitted",
  "detail": {"problem": "self", "who": ["Marc"], "more": 0, "limit": 100}}'::jsonb, 'the refusal names who can and the limit in whole units, as before');
select is(pg_temp.would('a1', format('select public.purchase_approval_detail_v1(%L, %L)', pg_temp.w(), pg_temp.k('no rate'))), '42501 purchase approval is not available',
  'nor is the page of the decision open to the one who sent a bill without a rate');

-- ── C · other decimals: a dinar has 1,000 fils, a yen no cents ──
do $s$ begin
  perform pg_temp.doc('dinar under', 'KWD', 30000, 3), pg_temp.doc('dinar over', 'KWD', 34000, 3);
  perform pg_temp.doc('yen under', 'JPY', 16000, 0.0062), pg_temp.doc('yen over', 'JPY', 17000, 0.0062);
end $s$;
select is(pg_temp.approval('dinar under'), 'done listed offered limit', '30.000 KWD at 3 are 90.00 EUR: below');
select is(pg_temp.approval('dinar over'), 'DKX11 not listed not offered -', '34.000 KWD at 3 are 102.00 EUR: above');
select is(pg_temp.approval('yen under'), 'done listed offered limit', '16,000 yen at 0.0062 are 99.20 EUR: below');
select is(pg_temp.approval('yen over'), 'DKX11 not listed not offered -', '17,000 yen at 0.0062 are 105.40 EUR: above');
select pg_temp.business(3);
select pg_temp.setting('single_approval_below_units', 100);
do $s$ begin
  perform pg_temp.doc('K99999', 'KWD', 99999), pg_temp.doc('K100000', 'KWD', 100000);
  perform pg_temp.doc('under', 'USD', 32500, 0.3075), pg_temp.doc('over', 'USD', 32600, 0.3075);
end $s$;
select is(pg_temp.approval('K99999'), 'done listed offered limit', '99.999 KWD are below 100');
select is(pg_temp.approval('K100000'), 'DKX11 not listed not offered -', '100.000 KWD are not');
select is(pg_temp.approval('under'), 'done listed offered limit', '325.00 USD at 0.3075 are 99.9375 KWD, rounded 99.938: below');
select is(pg_temp.approval('over'), 'DKX11 not listed not offered -', '326.00 USD at 0.3075 are 100.245 KWD: above');

-- ── D · the other person decides whatever the amount ──
select pg_temp.business(1);
select is(pg_temp.approval('over', 'a2'), 'done listed offered -', 'the other person approves above the limit');
select is(pg_temp.approval('under', 'a2'), 'done listed offered -', 'and below it');
select is(pg_temp.approval('no rate', 'a2'), '22023 the purchase no rate in USD has no recorded exchange rate listed offered -',
  'without a rate it waits for them, and as before an approval needs the rate first');

-- ── E · one's own after the approval: the release, the tax and the claim ──
do $s$ begin
  perform pg_temp.doc('undated under', 'USD', 10000, 0.95), pg_temp.doc('undated over', 'USD', 9600, 1.05), pg_temp.doc('undated lost', 'USD', 100, 0.95);
  perform pg_temp.doc('undated mine', 'USD', 10000, 0.95, 'c', null, 'c');
  perform pg_temp.approve('undated mine', 'a2'), pg_temp.approve('undated under', 'a2'), pg_temp.approve('undated over', 'a2'), pg_temp.approve('undated lost', 'a2');
  perform pg_temp.rate(pg_temp.k('undated lost'), null);
end $s$;
select is(pg_temp.would('a1', pg_temp.qualify('undated under')), 'done', 'the tax of a bill of 95.00 EUR is stated by who sent it');
select is(pg_temp.would('a1', pg_temp.qualify('undated over')), 'DKX11', 'the one of a bill of 100.80 EUR is not');
select is(pg_temp.would('a1', pg_temp.qualify('undated lost')), 'DKX11', 'nor the one of a bill without a rate');
select is(pg_temp.would('a1', pg_temp.qualify('undated mine')), 'DKX11', 'nor the one of a bill at one''s own rate');
do $s$ begin perform pg_temp.hold('undated mine'), pg_temp.hold('undated under'), pg_temp.hold('undated over'), pg_temp.hold('undated lost'); end $s$;
select is(pg_temp.would('a1', pg_temp.release('undated under')) || ', ' || pg_temp.own(pg_temp.k('undated under payable')), 'done, limit', 'a held bill of 95.00 EUR is released by who sent it');
select is(pg_temp.would('a1', pg_temp.release('undated over')) || ', ' || pg_temp.own(pg_temp.k('undated over payable')), 'DKX11, waits for Marc', 'one of 100.80 EUR is not');
select is(pg_temp.would('a1', pg_temp.release('undated lost')) || ', ' || pg_temp.own(pg_temp.k('undated lost payable')), 'DKX11, waits for Marc', 'nor one without a rate');
select is(pg_temp.would('a1', pg_temp.release('undated mine')) || ', ' || pg_temp.own(pg_temp.k('undated mine payable')), 'DKX11, waits for Marc', 'nor one at one''s own rate');

-- a claim in dollars: what the business owes Olga herself
create function pg_temp.claim(ref text, p_gross bigint, p_rate numeric, p_recorder text default 'd') returns void language plpgsql security definer as $$
declare v_doc uuid; v_event uuid := gen_random_uuid(); v_credit uuid;
begin
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (v_event, pg_temp.w(), 'expense', 'submitted', pg_temp.u('c1'), pg_temp.u('c1'), jsonb_build_object('amount_cents', p_gross, 'category', 'cleaning', 'note', ref), 'confirmed', now());
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, event_id)
  values (pg_temp.w(), pg_temp.u('c1'), 'credit', 'expense', p_gross, ref, '2026-06', v_event) returning id into v_credit;
  select o.purchase_id into v_doc from public.purchase_obligations o where o.legacy_member_credit_id = v_credit;
  set local session_replication_role = replica;
  update public.purchase_documents set currency = 'USD' where id = v_doc;
  update public.purchase_obligations set currency = 'USD' where purchase_id = v_doc;
  set local session_replication_role = origin;
  perform pg_temp.rate(v_doc, p_rate, p_recorder);
  insert into kept select current_setting('t.n'), ref, o.id from public.purchase_obligations o where o.purchase_id = v_doc;
end $$;
create function pg_temp.reimburse(ref text) returns text language sql as $$
  select format('select public.record_member_reimbursement_v1(%L, %L, 10, %s, %L, ''2026-06-02'', ''bank_transfer'', ''wire'')', pg_temp.w(), pg_temp.k(ref), pg_temp.rev(pg_temp.k(ref)), gen_random_uuid());
$$;
do $s$ begin perform pg_temp.claim('claim under', 10000, 0.95), pg_temp.claim('claim over', 9600, 1.05), pg_temp.claim('claim lost', 100, null), pg_temp.claim('claim mine', 10000, 0.95, 'c'); end $s$;
select is(pg_temp.would('a1', pg_temp.reimburse('claim under')) || ', ' || pg_temp.own(pg_temp.k('claim under')), 'done, limit', 'a part of a claim of 95.00 EUR is paid by whom it is owed to');
select is(pg_temp.would('a1', pg_temp.reimburse('claim over')) || ', ' || pg_temp.own(pg_temp.k('claim over')), 'DKX11, waits for Marc', 'a part of one of 100.80 EUR is not: the whole claim counts');
select is(pg_temp.would('a1', pg_temp.reimburse('claim lost')) || ', ' || pg_temp.own(pg_temp.k('claim lost')), 'DKX11, waits for Marc', 'nor one without a rate');

select is(pg_temp.would('a1', pg_temp.reimburse('claim mine')) || ', ' || pg_temp.own(pg_temp.k('claim mine')), 'DKX11, waits for Marc', 'nor one at one''s own rate');

-- ── F · who approved a bill does not pay it from 100 euros on ──
do $s$ begin
  perform pg_temp.doc('P-E9999', 'EUR', 9999, null, 'd'), pg_temp.doc('P-E10000', 'EUR', 10000, null, 'd'), pg_temp.doc('P-under', 'USD', 10000, 0.95, 'd'),
    pg_temp.doc('P-over', 'USD', 9600, 1.05, 'd'), pg_temp.doc('P-lost', 'USD', 100, 0.95, 'd'),
    pg_temp.doc('P-mine', 'USD', 10000, 0.95, 'd', null, 'c'), pg_temp.doc('P-nobody', 'USD', 10000, 0.95, 'd', null, null);
  perform pg_temp.approve('P-mine', 'a1'), pg_temp.approve('P-nobody', 'a1');
  perform pg_temp.approve('P-E9999', 'a1'), pg_temp.approve('P-E10000', 'a1'), pg_temp.approve('P-under', 'a1'), pg_temp.approve('P-over', 'a1'), pg_temp.approve('P-lost', 'a1');
  perform pg_temp.rate(pg_temp.k('P-lost'), null);
end $s$;
-- a credit the supplier gave, one in each currency
create function pg_temp.credit(ref text, p_cur text, p_rate numeric, p_bill text) returns void language plpgsql security definer as $$
declare v uuid;
begin
  perform pg_temp.doc(ref || ' note', p_cur, 5000, p_rate, 'd', p_bill);
  update public.purchase_documents set state = 'approved', decided_at = now(), decided_by_member_id = pg_temp.u('d1') where id = pg_temp.k(ref || ' note');
  insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
  values (pg_temp.w(), pg_temp.u('f1'), pg_temp.k(ref || ' note'), p_cur, 5000) returning id into v;
  insert into kept values (current_setting('t.n'), ref, v);
end $$;
do $s$ begin perform pg_temp.credit('credit EUR', 'EUR', null, 'P-E10000'), pg_temp.credit('credit USD', 'USD', 1, 'P-over'); end $s$;
select is(pg_temp.payer('P-lost', 'credit USD'), 'done, done, free', 'while the rule is off, who approved a bill pays it, with or without a rate');
select pg_temp.setting('payment_checker_from_units', 100);
select is(pg_temp.payer('P-E9999', 'credit EUR'), 'done, done, free', '99.99 EUR are paid by who approved them');
select is(pg_temp.payer('P-E10000', 'credit EUR'), 'DKX11, DKX11, waits for Marc', '100.00 EUR are not, in none of the three places');
select is(pg_temp.payer('P-under', 'credit USD'), 'done, done, free', '100.00 USD at 0.95 are 95.00 EUR: the same person pays');
select is(pg_temp.payer('P-over', 'credit USD'), 'DKX11, DKX11, waits for Marc', '96.00 USD at 1.05 are 100.80 EUR: another person pays');
select is(pg_temp.payer('P-lost', 'credit USD'), 'DKX11, DKX11, waits for Marc', 'and so it is without a rate');
select is(pg_temp.payer('P-mine', 'credit USD'), 'DKX11, DKX11, waits for Marc', 'at a rate the approver recorded, though it comes to 95.00 EUR');
select is(pg_temp.payer('P-nobody', 'credit USD'), 'DKX11, DKX11, waits for Marc', 'and at a rate nobody known recorded');

-- ── G · a credit note: what its bill says before it exists, and what is decided once it does ──
create function pg_temp.below(ref text) returns text language sql as $$
  select pg_temp.as_user('a1', format('select public.purchase_detail_v1(%L, %L)', pg_temp.w(), pg_temp.k(ref))) #>> '{credit_note_rule,below_cents}';
$$;
do $s$ begin
  perform pg_temp.doc('F-USD', 'USD', 50000, 1.05), pg_temp.doc('F-KWD', 'KWD', 50000, 3), pg_temp.doc('F-EUR', 'EUR', 50000);
  perform pg_temp.approve('F-USD', 'a2'), pg_temp.approve('F-KWD', 'a2'), pg_temp.approve('F-EUR', 'a2');
  perform pg_temp.doc('N-USD 9523', 'USD', 9523, 1.05, 'c', 'F-USD'), pg_temp.doc('N-USD 9524', 'USD', 9524, 1.05, 'c', 'F-USD'), pg_temp.doc('N-USD own rate', 'USD', 9000, 1.2, 'c', 'F-USD'),
    pg_temp.doc('N-KWD 33331', 'KWD', 33331, 3, 'c', 'F-KWD'), pg_temp.doc('N-KWD 33332', 'KWD', 33332, 3, 'c', 'F-KWD'), pg_temp.doc('N-lost', 'USD', 100, null, 'c', 'F-USD');
  perform pg_temp.doc('F-mine', 'USD', 50000, 1.05, 'c', null, 'c'), pg_temp.doc('F-JPY', 'JPY', 50000, 0.0061);
  perform pg_temp.approve('F-mine', 'a2'), pg_temp.approve('F-JPY', 'a2');
end $s$;
-- the draft ref in dollars at p_rate, as its form saves it for p_user: new, or saved again; a note when it names a bill
create function pg_temp.saves(p_user text, ref text, p_rate text, p_bill text default null) returns void language plpgsql as $$
declare v uuid := pg_temp.k(ref);
begin
  v := (pg_temp.as_user(p_user, format('select public.save_purchase_draft_v1(%L, %L, %s, %L::jsonb)', pg_temp.w(), gen_random_uuid(),
    coalesce((select d.revision from public.purchase_documents d where d.id = v), 0),
    jsonb_build_object('kind', case when p_bill is null then 'bill' else 'credit_note' end, 'purchase_id', v, 'supplier_id', pg_temp.u('f1'),
      'original_document_id', pg_temp.k(p_bill), 'original_reference', ref, 'original_date', '2026-06-01', 'payer_kind', 'unpaid', 'currency', 'USD',
      'exchange_rate', jsonb_build_object('rate', p_rate, 'rate_date', '2026-06-01', 'source', 'manual'),
      'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', 9000))))) ->> 'purchase_id')::uuid;
  insert into kept values ('1', ref, v) on conflict do nothing;
end $$;
select pg_temp.saves('a1', 'N-carried', '1.05', 'F-USD'), pg_temp.saves('a1', 'N-changed', '1.04', 'F-USD'), pg_temp.saves('a1', 'N-mine', '1.05', 'F-mine');
create function pg_temp.note(ref text) returns text language sql as $$
  select pg_temp.would('a1', pg_temp.apply(ref)) || case when (pg_temp.state('a1', ref) ->> 'can_approve')::boolean then ' offered' else ' not offered' end;
$$;
select is(pg_temp.below('F-EUR'), '10000', 'a note in euros may be applied by who records it below 100.00');
select is(pg_temp.below('F-USD') || ' ' || pg_temp.below('F-KWD') || ' ' || pg_temp.below('F-JPY'), '9524 33332 16393', 'in another currency the same at the rate Marc recorded for the bill: 95.24 USD at 1.05, 33.332 KWD at 3, 16393 yen at 0.0061');
select is(pg_temp.below('F-mine'), '0', 'and nothing at the rate Olga recorded for it');
select is(pg_temp.note('N-carried'), 'done offered', 'a note Olga saves at the rate of its bill has the recorder of that rate: 94.50 EUR are hers to apply');
select is(pg_temp.note('N-mine'), 'DKX11 not offered', 'at a rate of her own on the bill they are not, on the page and in the command alike');
select is(pg_temp.note('N-changed'), 'DKX11 not offered', 'nor at another rate than that of the bill, which she recorded with the note');
select is(pg_temp.records('a2', 'N-changed', 1.04)::numeric || ' ' || pg_temp.note('N-changed'), '1.04 done offered', 'until Marc states it');
select is(pg_temp.note('N-USD 9523') || ', ' || pg_temp.note('N-USD 9524'), 'done offered, DKX11 not offered', '95.23 USD at 1.05 are 99.9915 EUR, rounded 99.99: below; 95.24 USD are 100.002, rounded 100.00: not');
select is(pg_temp.note('N-KWD 33331') || ', ' || pg_temp.note('N-KWD 33332'), 'done offered, DKX11 not offered', '33.331 KWD at 3 are 99.993 EUR, rounded 99.99: below; 33.332 KWD are 99.996, rounded 100.00: not');
select is(pg_temp.note('N-lost'), 'DKX11 not offered', 'without a rate another person applies the note');
select is(pg_temp.note('N-USD own rate'), 'DKX11 not offered', '90.00 USD at the 1.2 of the note are 108.00 EUR, though they are 94.50 at the rate of its bill: the note counts');

-- ── H · the recorder follows the value: saving a draft again is no statement about its rate ──
-- who recorded the rate of ref, and how often its value changed
create function pg_temp.recorder(ref text) returns text language sql as $$
  select case x.recorded_by_member_id when pg_temp.u('c1') then 'Olga' when pg_temp.u('d1') then 'Marc' else 'nobody' end || ' ' || x.revision
    from public.document_exchange_rates x where x.document_id = pg_temp.k(ref);
$$;
do $s$ begin
  perform pg_temp.saves('a1', 'again', '0.95'), pg_temp.saves('a1', 'stated', '0.95'), pg_temp.saves('a1', 'changed', '0.95'), pg_temp.saves('a1', 'from Marc', '0.94');
  perform pg_temp.saves('a2', 'again', '0.950'), pg_temp.saves('a2', 'stated', '0.95'), pg_temp.saves('a2', 'changed', '0.96'), pg_temp.saves('a2', 'from Marc', '0.95');
  perform pg_temp.saves('a1', 'from Marc', '0.95');
end $s$;
select is(pg_temp.recorder('again') || ', ' || pg_temp.recorder('changed') || ', ' || pg_temp.recorder('from Marc'), 'Olga 1, Marc 2, Marc 2',
  'Marc saves the draft with the rate as it is: still Olga''s; with another: his, also after Olga saves it as it is');
select is(pg_temp.records('a2', 'stated', 0.95)::numeric || ' ' || pg_temp.recorder('stated'), '0.95 Marc 1', 'the command states a rate: also for the same value its caller is the recorder');
update public.purchase_documents set state = 'pending' where id in (pg_temp.k('again'), pg_temp.k('stated'), pg_temp.k('changed'), pg_temp.k('from Marc'));
select is(pg_temp.approval('again'), 'DKX11 not listed not offered -', 'the rate Marc only saved again is Olga''s: another person decides');
select is(pg_temp.approval('stated'), 'done listed offered limit', 'the one he stated counts for her: 85.50 EUR');
select is(pg_temp.approval('changed') || ', ' || pg_temp.approval('from Marc'), 'done listed offered limit, done listed offered limit', 'and so does the one he changed');

-- ── I · alone, nothing waits for a second person ──
update public.members set status = 'exited' where id = pg_temp.u('d1');
select is(pg_temp.approval('over'), 'done listed offered sole', 'alone, Olga approves above the limit');
select is(pg_temp.payer('P-over', 'credit USD'), 'done, done, sole', 'pays what she approved');
select is(pg_temp.payer('P-lost', 'credit USD'), 'done, done, sole', 'also without a rate');
select is(pg_temp.note('N-USD 9524'), 'done offered', 'and applies her own note');

-- ── J · nobody signed in calls the helpers ──
select is((select string_agg(f, ', ' order by f) from unnest(array['workspace_limit_minor(uuid, text)', 'money_at_rate(bigint, text, text, numeric)', 'purchase_amount_functional(uuid, bigint, uuid)',
    'purchase_gross_functional(uuid, uuid)', 'purchase_own_limit_in_document(uuid, uuid)', 'rate_counts_for_limit(public.document_exchange_rates, uuid)', 'purchase_needs_other_payer(public.purchase_obligations, uuid)']) f
   where to_regprocedure('public.' || f) is null or has_function_privilege('authenticated', to_regprocedure('public.' || f), 'execute')
      or has_function_privilege('anon', to_regprocedure('public.' || f), 'execute')), null, 'the six helpers exist and are for the functions of the purchases alone');
select * from finish();
rollback;
