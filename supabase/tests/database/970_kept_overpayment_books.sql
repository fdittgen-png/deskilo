-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A receipt above its invoice, the rest kept as the customer's credit and used on a second invoice: the bank account shows
-- the money once, on the day it came in, and each month's entries balance. Rolled back.
begin;
select plan(10);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-0000539500%s', lpad(n::text, 2, '0'))::uuid
$f$;
-- a statement as user n: its first value, or the code of the refusal
create or replace function pg_temp.run_as(p_n int, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  return v;
end
$f$;
create or replace function pg_temp.checked(p_from date, p_to date, p_user int default 1, p_delegated boolean default false)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.period_check_v1(%L, %L, %L, %L)::text', pg_temp.u(10), pg_temp.u(21), p_from, p_to),
                        p_delegated)
$f$;
create or replace function pg_temp.section(p_from date, p_to date, p_name text) returns jsonb language sql as $f$
  select pg_temp.checked(p_from, p_to)::jsonb -> p_name
$f$;
-- the state of the whole, then of the five sections
create or replace function pg_temp.states(p_answer text) returns text language sql as $f$
  select concat_ws(' ', a ->> 'state', '|', a #>> '{receivables,state}', a #>> '{postings,state}', a #>> '{provider,state}',
                   a #>> '{checks,state}', a #>> '{exports,state}')
    from (select p_answer::jsonb as a) x
$f$;
-- opening, every movement that is not zero, closing
create or replace function pg_temp.sums(p_from date, p_to date, p_currency text, p_part text default null) returns text language sql as $f$
  select concat_ws(' ', x ->> 'opening_cents',
                   (select string_agg(m.key || ' ' || m.value, ' ' order by m.key) from jsonb_each_text(x -> 'movements') m where m.value <> '0'),
                   x ->> 'closing_cents')
    from (select case when p_part is null then c else c -> p_part end as x
            from jsonb_array_elements(pg_temp.section(p_from, p_to, 'receivables') -> 'currencies') c
           where c ->> 'currency' = p_currency) y
$f$;
-- the entries of a section: reason, document, and the amounts that do not meet
create or replace function pg_temp.entries(p_answer text, p_section text, p_list text default 'differences') returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', d ->> 'reason', d ->> 'check', coalesce(nullif(d ->> 'number', ''), d ->> 'reference', d ->> 'subject'),
                                       (d ->> 'opening_cents') || '+' || (d ->> 'moved_cents') || '<>' || (d ->> 'closing_cents')),
                             ', ' order by n), 'none')
    from jsonb_array_elements(p_answer::jsonb -> p_section -> p_list) with ordinality z(d, n)
$f$;

-- ── what happened, and when ──
-- Everything this transaction has just written is dated p_at: a command stamps the present.
create or replace function pg_temp.dated(p_at timestamptz) returns void language plpgsql as $f$
begin
  set local session_replication_role = replica;
  update public.invoices set issued_at = p_at where workspace_id = pg_temp.u(10) and issued_at >= now();
  update public.invoices set voided_at = p_at where workspace_id = pg_temp.u(10) and voided_at >= now();
  update public.ledger_entries set created_at = p_at where workspace_id = pg_temp.u(10) and created_at >= now();
  update public.invoice_match_payments set matched_at = p_at where workspace_id = pg_temp.u(10) and matched_at >= now();
  update public.invoice_matches set matched_at = p_at where workspace_id = pg_temp.u(10) and matched_at >= now();
  update public.invoice_matches set writeoff_at = p_at where workspace_id = pg_temp.u(10) and writeoff_at >= now();
  update public.credit_note_refunds set paid_at = p_at where workspace_id = pg_temp.u(10) and paid_at >= now();
  update public.invoice_match_history set at = p_at where workspace_id = pg_temp.u(10) and at >= now();
  update public.events set created_at = p_at where workspace_id = pg_temp.u(10) and created_at >= now();
  update public.events set decided_at = p_at where workspace_id = pg_temp.u(10) and decided_at >= now();
  set local session_replication_role = origin;
end
$f$;
create or replace function pg_temp.id(p_number text) returns uuid language sql as $f$
  select id from public.invoices where workspace_id = pg_temp.u(10) and number = p_number
$f$;
create or replace function pg_temp.money(p_name text) returns uuid language sql as $f$
  select id from public.ledger_entries where workspace_id = pg_temp.u(10) and description = p_name
$f$;
create or replace function pg_temp.bill(p_at timestamptz, p_number text, p_cents int, p_member int default 12, p_credits text default null,
                                        p_currency text default 'EUR', p_site int default null, p_vat jsonb default '[]')
returns void language plpgsql as $f$
begin
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, credit_of_invoice_id, site_id, vat_totals)
  values (pg_temp.u(10), pg_temp.u(p_member), pg_temp.u(11), p_number, 'T',
          case when p_vat = '[]' then p_vat else jsonb_build_array(jsonb_build_object('label', 'T', 'amount_cents', p_cents, 'vat_percent', 20)) end, p_cents, p_currency, 'Customer', 'Check',
          'Owner', 'sig', pg_temp.id(p_credits), case when p_site is not null then pg_temp.u(p_site) end, p_vat);
  perform pg_temp.dated(p_at);
end
$f$;
create or replace function pg_temp.receive(p_at timestamptz, p_name text, p_cents int, p_member int default 12) returns void language plpgsql as $f$
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(10), pg_temp.u(p_member), 'credit', 'payment', p_cents, p_name, '2026-01');
  perform pg_temp.dated(p_at);
end
$f$;
create or replace function pg_temp.command(p_sql text) returns void language plpgsql as $f$
declare v text := pg_temp.run_as(1, p_sql);
begin
  if v like 'ERR%' then raise exception 'fixture: % answers %', p_sql, v; end if;
end
$f$;
-- a payment received and applied at one moment
create or replace function pg_temp.pay(p_at timestamptz, p_number text, p_cents int, p_resolution text, p_member int default 12) returns void language plpgsql as $f$
begin
  perform pg_temp.receive(p_at, 'P-' || p_number, p_cents, p_member);
  perform pg_temp.command(format('select public.match_invoice(%L, %L, %L, ''note'')::text', pg_temp.id(p_number), pg_temp.money('P-' || p_number), p_resolution));
  perform pg_temp.dated(p_at);
end
$f$;
-- what the check says after p_damage, which is then undone
create or replace function pg_temp.after(p_damage text, p_read text) returns text language plpgsql as $f$
declare v text;
begin
  begin
    execute p_damage;
    execute p_read into v;
    raise exception 'undo' using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null;
  end;
  return v;
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'check-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, invoice_legal, feature_flags)
values (pg_temp.u(10), 'Check', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{}',
        '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingPeriods": true, "onlinePayments": true, "vatManagement": true, "bankImport": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(11), pg_temp.u(10), pg_temp.u(1), true, true, 'active'), (pg_temp.u(12), pg_temp.u(10), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(13), pg_temp.u(10), pg_temp.u(3), false, false, 'active');
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values
  (pg_temp.u(21), pg_temp.u(10), 'Main', '111', 'FR', true), (pg_temp.u(22), pg_temp.u(10), 'Annex', '222', 'FR', false);
delete from public.validation_policies where workspace_id = pg_temp.u(10);
do $f$
declare r record;
begin
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('write_off', '654', 'expense'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.command(format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(10), pg_temp.u(21), r.role, r.code, r.kind));
  end loop;


  -- 150.00 on an invoice of 100.00 on 14 November; the 50.00 kept pays half of a second invoice on 5 December
  perform pg_temp.bill('2026-11-13 10:00+01', 'A', 10000);
  perform pg_temp.pay('2026-11-14 10:00+01', 'A', 15000, 'over_credit_note');
  perform pg_temp.bill('2026-11-20 10:00+01', 'B', 10000);
  perform pg_temp.command(format('select public.apply_payment_to_invoices(%L, %L, %L, ''rest'')::text', pg_temp.u(10),
    (select credit_ledger_id from public.invoice_matches where invoice_id = pg_temp.id('A')),
    jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.id('B'), 'amount_cents', 5000))));
  perform pg_temp.dated('2026-12-05 10:00+01');
  -- another customer: 60.00 of 100.00 in November, the rest in December, all real money
  perform pg_temp.bill('2026-11-13 11:00+01', 'C', 10000, 13);
  perform pg_temp.pay('2026-11-15 10:00+01', 'C', 6000, 'under_accepted', 13);
  raise warning 'NOVEMBER BEFORE THE SECOND RECEIPT %', (select string_agg(concat_ws(' ', e->>'kind', e->>'number', e->>'day', (select string_agg(concat_ws(' ', l->>'role', l->>'debit_cents', l->>'credit_cents'), ', ') from jsonb_array_elements(e->'lines') l)), ' ; ')
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.compute_postings(%L, %L, ''2026-11-01'', ''2026-11-30'')::text', pg_temp.u(10), pg_temp.u(21)))::jsonb -> 'postings') e where e ->> 'document_id' = pg_temp.id('C')::text);
  perform set_config('t.nov', (select sum((l->>'debit_cents')::bigint)::text from jsonb_array_elements(pg_temp.run_as(1, format('select public.compute_postings(%L, %L, ''2026-11-01'', ''2026-11-30'')::text', pg_temp.u(10), pg_temp.u(21)))::jsonb -> 'postings') e, jsonb_array_elements(e->'lines') l where e ->> 'document_id' = pg_temp.id('C')::text and l->>'role'='bank'), false);
  perform pg_temp.receive('2026-12-06 10:00+01', 'P-C2', 4000, 13);
  perform pg_temp.command(format('select public.match_invoice(%L, %L, ''exact'', '''')::text', pg_temp.id('C'), pg_temp.money('P-C2')));
  perform pg_temp.dated('2026-12-06 10:00+01');
end
$f$;
create or replace function pg_temp.books(p_from date, p_to date) returns jsonb language sql as $f$
  select pg_temp.run_as(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(10), pg_temp.u(21), p_from, p_to))::jsonb -> 'postings'
$f$;
-- debit less credit of one account role for the documents named
create or replace function pg_temp.acc(p_from date, p_to date, p_role text, p_docs text[]) returns bigint language sql as $f$
  select coalesce(sum(coalesce((l ->> 'debit_cents')::bigint, 0) - coalesce((l ->> 'credit_cents')::bigint, 0)), 0)::bigint
    from jsonb_array_elements(pg_temp.books(p_from, p_to)) e cross join lateral jsonb_array_elements(e -> 'lines') l
   where l ->> 'role' = p_role and (e ->> 'document_id')::uuid in (select pg_temp.id(n) from unnest(p_docs) n)
$f$;
create or replace function pg_temp.off(p_from date, p_to date) returns bigint language sql as $f$
  select coalesce(sum(abs(x.d)), 0)::bigint from (select (select sum(coalesce((l ->> 'debit_cents')::bigint, 0) - coalesce((l ->> 'credit_cents')::bigint, 0))
     from jsonb_array_elements(e -> 'lines') l) as d from jsonb_array_elements(pg_temp.books(p_from, p_to)) e) x
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $x$ begin raise warning 'ENTRIES %', (select string_agg(concat_ws(' ', e->>'kind', e->>'day', e->>'number', (select string_agg(concat_ws(' ', l->>'role', l->>'debit_cents', '/', l->>'credit_cents'), ', ') from jsonb_array_elements(e->'lines') l)), E'\n') from jsonb_array_elements(pg_temp.books('2026-11-01','2026-12-31')) e); end $x$;
select is(pg_temp.acc('2026-11-01','2026-11-30','bank','{A,B}'), 15000::bigint, 'November: the bank account shows the 150.00 that came in');
select is(pg_temp.acc('2026-12-01','2026-12-31','bank','{A,B}'), 0::bigint, 'December: using the credit moves nothing on the bank account');
select is(pg_temp.acc('2026-11-01','2026-12-31','bank','{A,B}'), 15000::bigint, 'both months: 150.00 once');
select is(pg_temp.acc('2026-11-01','2026-12-31','customers','{A,B}'), 5000::bigint, 'the customer owes 50.00');
select is(pg_temp.off('2026-11-01','2026-11-30'), 0::bigint, 'November: debit and credit agree');
select is(pg_temp.off('2026-12-01','2026-12-31'), 0::bigint, 'December: debit and credit agree');
select is(pg_temp.acc('2026-11-01','2026-11-30','bank','{C}'), 6000::bigint, 'two receipts on one invoice: November shows its 60.00');
select is(pg_temp.acc('2026-12-01','2026-12-31','bank','{C}'), 4000::bigint, 'and December its 40.00');
select is(pg_temp.section('2026-11-01','2026-12-31','postings') ->> 'state', 'clean', 'what the check of the period says of it');
select is(current_setting('t.nov'), '6000', 'November read before the second receipt: 60.00');
select * from finish();
rollback;
