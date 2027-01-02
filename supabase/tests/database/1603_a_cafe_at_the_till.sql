-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A cafe sells what it makes and takes meal vouchers: a coffee and a dish are sold without a count, a voucher pays a part or the whole,
-- its return goes back to it, and what the company behind the vouchers owes stands open until the bank has it. Rolled back.
begin;
select plan(52);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.told(p_sql text) returns text language plpgsql as $$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := sqlstate || ' ' || coalesce(case when d like '{%' then concat_ws(' ', d::jsonb ->> 'reason', d::jsonb ->> 'left') end, nullif(d, ''), sqlerrm);
  end;
  reset role;
  return v;
end $$;
create function pg_temp.call(p_fn text, variadic p_args text[]) returns text language sql as $$
  select pg_temp.told(format('select public.%s(%L, %s)::text', p_fn, pg_temp.u(101), (select string_agg(case when a is null then 'null' else quote_literal(a) end, ', ' order by n) from unnest(p_args) with ordinality x(a, n)))) $$;
create function pg_temp.r() returns text language sql volatile as $$ select gen_random_uuid()::text $$;
-- a draft of items (id, quantity) at the till: the id of the receipt, or the refusal
create function pg_temp.draft(p_items jsonb) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.call('counter_receipt_draft_v1', pg_temp.r(), null, null, jsonb_build_object('till_id', current_setting('t.till'), 'lines',
    (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u((x ->> 0)::int), 'quantity', x ->> 1)) from jsonb_array_elements(p_items) x))::text);
  return case when v like '{%' then v::jsonb ->> 'receipt_id' else v end;
end $$;
-- issued with these tenders (kind, amount): its state and total, or the refusal
create function pg_temp.sell(p_name text, p_items jsonb, p_tenders jsonb) returns text language plpgsql as $$
declare v_id text := pg_temp.draft(p_items); v text;
begin
  perform set_config('t.' || p_name, v_id, true);
  v := pg_temp.call('counter_receipt_finalize_v1', pg_temp.r(), v_id, '1',
    (select jsonb_agg(jsonb_build_object('kind', x ->> 0, 'amount_minor', x -> 1) || case when x -> 2 is null then '{}' else jsonb_build_object('cash_given_minor', x -> 2) end)
       from jsonb_array_elements(p_tenders) x)::text);
  return case when v like '{%' then (select state || ' ' || total_minor from public.counter_receipts where id = v_id::uuid) else v end;
end $$;
create function pg_temp.paid(p_name text) returns text language sql as $$
  select string_agg(concat_ws(' ', kind, amount_minor, change_minor), ', ' order by part) from public.counter_tenders where receipt_id = current_setting('t.' || p_name)::uuid $$;
-- the first lines of a sale taken back
create function pg_temp.correct(p_name text, p_sale text, p_lines int[]) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.call('counter_receipt_correct_v1', pg_temp.r(), current_setting('t.' || p_sale), jsonb_build_object('reason', 'x', 'lines',
    (select jsonb_agg(jsonb_build_object('corrects_line_id', l.id, 'quantity', '1')) from public.counter_receipt_lines l
      where l.receipt_id = current_setting('t.' || p_sale)::uuid and l.line_no = any (p_lines)))::text);
  perform set_config('t.' || p_name, v::jsonb ->> 'receipt_id', true);
  return 'corrected';
end $$;
create function pg_temp.refund(p_name text, p_parts jsonb) returns text language plpgsql as $$
declare v text;
begin
  v := pg_temp.call('counter_refund_v1', pg_temp.r(), current_setting('t.' || p_name),
    (select jsonb_agg(jsonb_build_object('kind', x ->> 0, 'amount_minor', x -> 1) || case when x ->> 0 = 'cash' then jsonb_build_object('till_id', current_setting('t.till')) else '{}' end)
       from jsonb_array_elements(p_parts) x)::text);
  return case when v like '{%' then 'left ' || (v::jsonb ->> 'left_minor') else v end;
end $$;
create function pg_temp.save(p_service int, p_seen jsonb, p_changes jsonb) returns text language plpgsql as $$
declare v text := pg_temp.call('save_service_v1', pg_temp.u(p_service)::text, pg_temp.r(), p_seen::text, p_changes::text);
begin
  return case when v like '{%' then coalesce(v::jsonb ->> 'at_till', 'none') else v end;
end $$;
create function pg_temp.open() returns text language sql as $$
  select string_agg(concat_ws(' ', d ->> 'kind', nullif(d ->> 'till', ''), d ->> 'left_cents'), ' | ' order by n)
    from jsonb_array_elements(public.till_cards_open(pg_temp.u(101), public.workspace_today(pg_temp.u(101)))) with ordinality x(d, n) $$;
create function pg_temp.holds(p_role text, p_qualifier text default null) returns bigint language sql as $$
  select coalesce(sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101))) -> 'postings') p,
         jsonb_array_elements(p -> 'lines') l
   where l ->> 'role' = p_role and l ->> 'qualifier' is not distinct from p_qualifier $$;
create function pg_temp.pay(p_line int, p_days jsonb, p_fee bigint) returns text language sql as $$
  select pg_temp.told(format('select concat(r ->> ''status'', '' '', r ->> ''left_cents'') from public.match_bank_line_till_cards_v1(%L, %L, %L, false, %L) r', pg_temp.u(p_line), p_days, p_fee, pg_temp.r())) $$;
create function pg_temp.days(p_kind text, p_told boolean default true) returns jsonb language sql as $$
  select jsonb_agg(case when p_told then d else d - 'kind' end) from jsonb_array_elements(public.till_cards_open(pg_temp.u(101), public.workspace_today(pg_temp.u(101)))) d where d ->> 'kind' = p_kind $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', '1@cafe.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, live_since, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Cafe', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', now(), 'vat_registered',
   '{"moneyTab": true, "services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "stockManagement": true, "purchases": true, "bankImport": true, "expenses": true, "accountingBook": true, "accountingConnectors": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites (id, workspace_id, name, country_code, is_default) values (pg_temp.u(301), pg_temp.u(101), 'Place', 'FR', true);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Reduced', 10, 'S', true, 'reduced');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"');
insert into public.services (id, workspace_id, name, price_cents, active) values (pg_temp.u(401), pg_temp.u(101), 'Coffee', 250, true), (pg_temp.u(402), pg_temp.u(101), 'Dish of the day', 1400, true);
insert into public.book_accounts (id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(301), code, code, kind, true
  from (values (701, '530000', 'asset'), (702, '511500', 'asset'), (704, '411000', 'asset'), (705, '706000', 'income'), (707, '445710', 'liability'), (709, '627000', 'expense'), (711, '512000', 'asset'),
               (712, '467100', 'asset')) a(n, code, kind);
insert into public.book_mappings (workspace_id, issuer_site_id, role, account_id, effective_from)
select pg_temp.u(101), pg_temp.u(301), role, pg_temp.u(n), '2020-01-01'
  from (values ('cash', 701), ('card_receipts', 702), ('customers', 704), ('revenue', 705), ('vat_output', 707), ('expenses', 709), ('bank', 711)) m(role, n);
select set_config('t.till', pg_temp.call('counter_till_save_v1', pg_temp.r(), null, 'Bar', pg_temp.u(301)::text, 'true')::jsonb ->> 'till_id', true);
select set_config('t.session', pg_temp.call('counter_session_open_v1', pg_temp.r(), current_setting('t.till'), '10000', null)::jsonb ->> 'session_id', true);

-- ── a service with a key at the till ──
select is((select string_agg(at_till::text, ' ') from public.services where workspace_id = pg_temp.u(101)), 'false false', 'no service is at the till by itself');
select is(pg_temp.save(401, '{"at_till": false}', '{"at_till": true}'), 'true', 'a service is put at the till');
select is(pg_temp.save(401, '{"at_till": false}', '{"at_till": true}'), 'true', 'twice is once');
select is(pg_temp.save(401, '{"at_till": false}', '{"at_till": false}'), 'DK409 changed_meanwhile', 'a page that saw it without a key does not take the key away');
select ok(pg_temp.save(401, '{"at_till": true}', '{"at_till": null}') like '% required%' or pg_temp.save(401, '{"at_till": true}', '{"at_till": null}') not in ('true', 'false'), 'it is one or the other');
select is(pg_temp.save(402, '{"name": "Dish of the day"}', '{"name": "Dish"}'), 'false', 'an app that knows no key leaves it as it is');
select ok((select public.configuration_row_spec()::text like '%"at_till"%'), 'the key travels with a configuration');

-- ── a coffee and a dish without a count ──
select is(pg_temp.sell('s1', '[[401, "1"], [402, "1"]]', '[["cash", 1650, 2000]]'), 'finalized 1650', 'a coffee and a dish are sold on one receipt');
select is(pg_temp.paid('s1'), 'cash 1650 350', 'for cash, with the change');
select is((select count(*) from public.stock_movements where workspace_id = pg_temp.u(101)), 0::bigint, 'and no stock moves');

-- ── a voucher only where the business takes them ──
select is(pg_temp.sell('no', '[[402, "1"]]', '[["meal_voucher", 1400]]'), 'DKL06 meal_vouchers_off', 'a business that takes no vouchers refuses one');
select is((select state from public.counter_receipts where id = current_setting('t.no')::uuid), 'draft', 'and the sale stays a draft');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.meal_vouchers', 'true');
select is(pg_temp.sell('s2', '[[401, "1"], [402, "1"]]', '[["meal_voucher", 1100], ["cash", 550, 600]]'), 'finalized 1650', 'a voucher pays a part and cash the rest');
select is(pg_temp.paid('s2'), 'meal_voucher 1100, cash 550 50', 'the receipt keeps both, the change is of the cash');
select is(pg_temp.sell('s3', '[[402, "1"]]', '[["meal_voucher", 1400]]'), 'finalized 1400', 'a voucher pays a whole sale');
select is(pg_temp.sell('no', '[[402, "1"]]', '[["meal_voucher", 1500]]'), 'DKL06 tender_sum', 'never more than the sale');
select is(pg_temp.sell('no', '[[402, "1"]]', '[["meal_voucher", 1400, 1500]]'), 'DKL06 cash_given', 'nothing is given back as change on it');

-- ── a voucher and a card ──
select set_config('t.s4', pg_temp.draft('[[402, "1"]]'), true);
select set_config('t.card', pg_temp.call('counter_tender_request_v1', pg_temp.r(), current_setting('t.s4'), 'card', '300')::jsonb ->> 'tender_id', true);
do $$ begin perform pg_temp.call('counter_tender_resolve_v1', pg_temp.r(), current_setting('t.card'), 'accepted', 'K-1'); end $$;
update public.setting_values set value = 'false' where workspace_id = pg_temp.u(101) and key = 'counter.meal_vouchers';
select ok(pg_temp.call('counter_receipt_finalize_v1', pg_temp.r(), current_setting('t.s4'), '1',
  jsonb_build_array(jsonb_build_object('tender_id', current_setting('t.card')), '{"kind": "meal_voucher", "amount_minor": 1100}'::jsonb)::text) like '{%',
  'a sale whose card has paid is finished, although the vouchers were switched off meanwhile');
update public.setting_values set value = 'true' where workspace_id = pg_temp.u(101) and key = 'counter.meal_vouchers';
select is(pg_temp.paid('s4'), 'card 300, meal_voucher 1100', 'with both on its receipt');

-- ── given back in its own way ──
select is(pg_temp.correct('c2', 's2', '{1,2}'), 'corrected', 'the whole sale comes back');
select is(pg_temp.refund('c2', '[["cash", 1650]]'), 'DKL08 refund_voucher_first 550', 'what the voucher paid is not given back in cash');
select is(pg_temp.refund('c2', '[["meal_voucher", 1650]]'), 'DKL08 refund_voucher 1100', 'nor the cash to the voucher');
select is(pg_temp.refund('c2', '[["cash", 550], ["other", 1]]'), 'DKL08 refund_voucher_first 550', 'nor another way');
select is(pg_temp.refund('c2', '[["meal_voucher", 1100], ["cash", 550]]'), 'left 0', 'each goes back the way it came');
select is(pg_temp.refund('c2', '[["meal_voucher", 1]]'), 'DKL08 refund_beyond 0', 'once');
select is(pg_temp.correct('c4', 's4', '{1}'), 'corrected', 'the sale with the card comes back');
select is(pg_temp.refund('c4', '[["other", 300], ["meal_voucher", 1100]]'), 'left 0', 'the card gets its part and the voucher its own');
select is(pg_temp.correct('c1', 's1', '{1}'), 'corrected', 'a coffee paid in cash');
select is(pg_temp.refund('c1', '[["meal_voucher", 250]]'), 'DKL08 refund_voucher 0', 'is not given back to a voucher');
select is(pg_temp.refund('c1', '[["cash", 250]]'), 'left 0', 'but in cash');

-- ── the signing unit reads a voucher as money that is no cash ──
select ok(pg_get_functiondef('public.counter_tse_begin_v1'::regproc) like '%''card'', ''meal_voucher'', ''other''%', 'the signing unit is asked with a voucher too');

-- ── the closing agrees ──
-- the drawer: 100.00 + 16.50 + 5.50 - 5.50 - 2.50
select is(pg_temp.call('counter_session_close_v1', pg_temp.r(), current_setting('t.session'), '11400', null, null, '0')::jsonb ->> 'difference_minor', '0', 'the drawer holds the cash and nothing of the vouchers');
select set_config('t.close', pg_temp.call('counter_day_close_v1', pg_temp.r(), pg_temp.u(301)::text, public.workspace_today(pg_temp.u(101))::text), true);
select is(current_setting('t.close')::jsonb #> '{report,sales_by_tender}', '{"card": "300", "cash": "2200", "meal_voucher": "3600"}'::jsonb, 'the closing names the vouchers beside cash and card');
select is(current_setting('t.close')::jsonb #> '{report,refunds}', '{"cash": "800", "other": "300", "meal_voucher": "2200"}'::jsonb, 'and what went back to them');
select is((select sum(v::bigint) from jsonb_each_text(current_setting('t.close')::jsonb #> '{report,sales_by_tender}') x(k, v)),
  (current_setting('t.close')::jsonb #>> '{report,sales_total_minor}')::bigint::numeric, 'together they are the sales');

-- ── owed until the bank has it ──
select is(pg_temp.holds('card_receipts', 'meal_voucher'), 1400::bigint, 'the books hold what the vouchers still owe');
select is(pg_temp.holds('card_receipts'), 0::bigint, 'the card takings are an amount of their own');
select is(pg_temp.holds('customers'), 0::bigint, 'nobody else owes anything');
select is((select string_agg(distinct l ->> 'account_code', ' ') from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101))) -> 'postings') p,
  jsonb_array_elements(p -> 'lines') l where l ->> 'qualifier' = 'meal_voucher'), '511500', 'on the account of the card receipts where no other is chosen');
insert into public.book_mappings (workspace_id, issuer_site_id, role, account_id, effective_from) values (pg_temp.u(101), pg_temp.u(301), 'card_receipts:meal_voucher', pg_temp.u(712), '2020-01-01');
select is((select string_agg(distinct l ->> 'account_code', ' ') from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101))) -> 'postings') p,
  jsonb_array_elements(p -> 'lines') l where l ->> 'qualifier' = 'meal_voucher'), '467100', 'and on one of their own where it is');
select is(pg_temp.open(), 'meal_voucher Bar 1400', 'the day waits for the company behind the vouchers, the card is even');

insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
select pg_temp.u(900), pg_temp.u(101), 'camt053', 'FR76', 'EUR', repeat('c', 64), d, d from public.workspace_today(pg_temp.u(101)) d;
insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash, state)
select pg_temp.u(n), pg_temp.u(900), pg_temp.u(101), 'FR76', n, d, d, cents, 'EUR', 'T' || n, 'REF' || n, lpad(n::text, 64, '7'), 'open' from public.workspace_today(pg_temp.u(101)) d, (values (1001, 1340), (1002, 500)) x(n, cents);
select is((public.bank_line_till_cards((select l from public.bank_statement_lines l where l.id = pg_temp.u(1001)), public.till_cards_open(pg_temp.u(101)), 62) -> 'till_card_candidates') #>> '{0,kind}',
  'meal_voucher', 'a movement is offered the day and told what it is');
select is(pg_temp.pay(1001, pg_temp.days('meal_voucher', false), 60), 'DKB02 changed', 'an app that does not know vouchers does not book them as card takings');
select is(pg_temp.pay(1001, pg_temp.days('meal_voucher'), 60), 'matched 0', 'the movement pays them less the commission');
select is(pg_temp.open(), null, 'nothing is open any more');
select is(pg_temp.holds('card_receipts', 'meal_voucher'), 0::bigint, 'and nobody owes anything');
select is(public.bank_line_till_cards((select l from public.bank_statement_lines l where l.id = pg_temp.u(1001)), '[]', 62) #>> '{till_cards,0,kind}', 'meal_voucher', 'the movement says what it paid');
select is(pg_temp.told(format('select r ->> ''status'' from public.unmatch_bank_line_till_cards_v1(%L, ''wrong'', %L) r', pg_temp.u(1001), pg_temp.r())), 'open', 'it can be taken back');
select is(pg_temp.open() || ' ' || (select string_agg(kind || ' ' || amount_cents, ' ' order by amount_cents) from public.till_card_matches where workspace_id = pg_temp.u(101)),
  'meal_voucher Bar 1400 meal_voucher -1400 meal_voucher 1400', 'and the vouchers are open again');

-- ── the check of a period ──
create function pg_temp.late(p_days int) returns text language plpgsql as $$
begin
  update public.counter_day_closes set business_date = public.workspace_today(pg_temp.u(101)) - p_days where workspace_id = pg_temp.u(101);
  return (select string_agg(concat_ws(' ', x ->> 'reason', x ->> 'days', x ->> 'total_cents'), ' | ')
            from jsonb_array_elements(public.period_check_cards(pg_temp.u(101), pg_temp.u(301), true, public.workspace_today(pg_temp.u(101)))) x);
end $$;
alter table public.counter_day_closes disable trigger user;
select is(pg_temp.late(45), 'till_cards_unpaid 10 300', 'vouchers have more days than card takings');
select is(pg_temp.late(46), 'till_cards_unpaid 10 300 | till_vouchers_unpaid 45 3600', 'after them the check names the vouchers by themselves');
alter table public.counter_day_closes enable trigger user;
select is((select count(*) from public.setting_definitions where key in ('counter.meal_vouchers', 'bank.meal_voucher_days_unpaid') and editable), 2::bigint, 'both settings have their place');

select * from finish();
rollback;
