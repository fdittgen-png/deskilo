-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- Whether a period adds up. October is the plain case: 100.00 was owed, 120.00 is billed, 20.00 credited, 50.00 paid and
-- 10.00 written off, so 140.00 is owed. November holds everything else that moves an amount: a partial refund, a
-- cancelled invoice, a payment undone, two invoices grouped into one, a payment above its invoice (the rest kept as a
-- credit, or accepted), money nobody applied, a payment that waits and is refused in December, a second currency, and two
-- payments one minute apart on both sides of midnight in Paris. December adds an invoice of another site and a tax that
-- is due later. Then each damage prevents a clean answer and names its document: a payment gone from the ledger, one
-- applied twice, a section that cannot be read, a change after the export. Rolled back.
begin;
select plan(55);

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

  -- before October: 100.00 owed
  perform pg_temp.bill('2026-09-10 10:00+02', 'A1', 6000);
  perform pg_temp.bill('2026-09-11 10:00+02', 'A2', 4000);
  -- October
  perform pg_temp.bill('2026-10-05 10:00+02', 'B1', 12000);
  perform pg_temp.bill('2026-10-08 10:00+02', 'B1-C', -2000, 12, 'B1');
  perform pg_temp.pay('2026-10-12 10:00+02', 'A1', 2000, 'under_accepted');
  perform pg_temp.pay('2026-10-14 10:00+02', 'A2', 3000, 'under_accepted');
  update public.invoice_matches set writeoff_at = '2026-10-20 10:00+02' where invoice_id = pg_temp.id('A2');
  perform pg_temp.dated('2026-10-20 10:00+02');

  -- November, another customer: an invoice paid in part and credited, so 10.00 of the 30.00 credited is paid back
  perform pg_temp.bill('2026-11-02 10:00+01', 'R', 10000, 13);
  perform pg_temp.pay('2026-11-03 10:00+01', 'R', 8000, 'under_accepted', 13);
  perform pg_temp.bill('2026-11-04 10:00+01', 'R-C', -3000, 13, 'R');
  perform pg_temp.command(format('select public.settle_credit_invoice(%L, ''back'')::text', pg_temp.id('R-C')));
  perform pg_temp.dated('2026-11-05 10:00+01');
  -- a cancelled one
  perform pg_temp.bill('2026-11-06 10:00+01', 'V', 500, 13);
  perform pg_temp.command(format('select public.void_invoice(%L)::text', pg_temp.id('V')));
  perform pg_temp.dated('2026-11-07 10:00+01');
  -- a payment undone from its bank line: the record first, then the part and the match go, as the command does it
  perform pg_temp.bill('2026-11-08 10:00+01', 'U', 700, 13);
  perform pg_temp.pay('2026-11-09 10:00+01', 'U', 700, 'exact', 13);
  set local session_replication_role = replica;
  insert into public.bank_line_unmatches (workspace_id, line_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at,
                                          original_event_id, reversal_event_id, reason, request_id, actor_member_id, created_datetime, modified_datetime, company_id)
  select p.workspace_id, gen_random_uuid(), p.invoice_id, p.payment_ledger_id, p.amount_cents, p.resolution, p.matched_at, p.event_id,
         gen_random_uuid(), 'wrong invoice', gen_random_uuid(), pg_temp.u(11), '2026-11-10 10:00+01', now(), p.company_id
    from public.invoice_match_payments p where p.invoice_id = pg_temp.id('U');
  set local session_replication_role = origin;
  delete from public.invoice_match_payments where invoice_id = pg_temp.id('U');
  delete from public.invoice_matches where invoice_id = pg_temp.id('U');
  perform pg_temp.dated('2026-11-10 10:00+01');
  -- two grouped into one
  perform pg_temp.bill('2026-11-11 10:00+01', 'S1', 100, 13);
  perform pg_temp.bill('2026-11-11 11:00+01', 'S2', 200, 13);
  perform pg_temp.bill('2026-11-12 10:00+01', 'S', 300, 13);
  set local session_replication_role = replica;
  update public.invoices set kind = 'settlement' where id = pg_temp.id('S');
  update public.invoices set settled_by_invoice_id = pg_temp.id('S') where id in (pg_temp.id('S1'), pg_temp.id('S2'));
  set local session_replication_role = origin;
  -- 60.00 for 50.00, the rest kept as a credit; 10.00 for 9.00, accepted; 2.50 nobody applied
  perform pg_temp.bill('2026-11-13 10:00+01', 'K', 5000, 13);
  perform pg_temp.pay('2026-11-14 10:00+01', 'K', 6000, 'over_credit_note', 13);
  perform pg_temp.bill('2026-11-15 10:00+01', 'F', 900, 13);
  perform pg_temp.pay('2026-11-16 10:00+01', 'F', 1000, 'over_forced', 13);
  perform pg_temp.receive('2026-11-17 10:00+01', 'W', 250, 13);
  -- a payment that waits at the end of November and is refused on 3 December
  perform pg_temp.bill('2026-11-18 10:00+01', 'J', 400, 13);
  perform pg_temp.receive('2026-11-28 10:00+01', 'P-J', 400, 13);
  insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(10), 'invoice_payment', 1);
  perform pg_temp.command(format('select public.match_invoice(%L, %L, ''exact'', ''note'')::text', pg_temp.id('J'), pg_temp.money('P-J')));
  delete from public.validation_policies where workspace_id = pg_temp.u(10);
  perform pg_temp.dated('2026-11-28 10:00+01');
  update public.events set status = 'rejected', decided_at = now()
   where id = (select event_id from public.invoice_matches where invoice_id = pg_temp.id('J'));
  perform public.release_invoice_payment((select event_id from public.invoice_matches where invoice_id = pg_temp.id('J')));
  perform pg_temp.dated('2026-12-03 10:00+01');
  -- yen
  perform pg_temp.bill('2026-11-19 10:00+01', 'Y', 5000, 13, null, 'JPY');
  -- half a minute before midnight in Paris, and half a minute after it (still November in UTC)
  perform pg_temp.bill('2026-11-20 10:00+01', 'L1', 1100, 13);
  perform pg_temp.bill('2026-11-20 11:00+01', 'L2', 1200, 13);
  perform pg_temp.pay('2026-11-30 23:59:30+01', 'L1', 1100, 'exact', 13);
  perform pg_temp.pay('2026-12-01 00:00:30+01', 'L2', 1200, 'exact', 13);
  -- December: an invoice of the annex, and one whose tax is due when it is paid
  perform pg_temp.bill('2026-12-04 10:00+01', 'O', 300, 13, null, 'EUR', 22);
  perform pg_temp.bill('2026-12-05 10:00+01', 'T', 1200, 13, null, 'EUR', null,
    '[{"percent": 20, "category": "S", "gross_cents": 1200, "net_cents": 1000, "vat_cents": 200}]');
end
$f$;
-- a credit note paid back in three parts: one in August, whose file is made on 1 September, and two in September, one of
-- them for a day in August, one kept as credit
create or replace function pg_temp.paid_in_parts() returns void language plpgsql as $f$
begin
  perform pg_temp.bill('2026-08-01 10:00+02', 'Z', 10000, 13);
  perform pg_temp.pay('2026-08-02 10:00+02', 'Z', 10000, 'exact', 13);
  perform pg_temp.bill('2026-08-03 10:00+02', 'Z-C', -6000, 13, 'Z');
  perform pg_temp.command(format('select public.settle_credit_invoice(%L, ''one'', 1000)::text', pg_temp.id('Z-C')));
  perform pg_temp.dated('2026-08-20 10:00+02');
  perform pg_temp.export('2026-08-01', '2026-08-31');
  update public.book_exports set exported_at = '2026-09-01 09:00+02' where workspace_id = pg_temp.u(10) and period_from = '2026-08-01';
  perform pg_temp.command(format('select public.settle_credit_invoice(%L, ''two'', 2000, ''2026-08-25'')::text', pg_temp.id('Z-C')));
  perform pg_temp.dated('2026-09-05 10:00+02');
  perform pg_temp.command(format('select public.settle_credit_invoice(%L, ''three'', 500, null, ''credit'')::text', pg_temp.id('Z-C')));
  perform pg_temp.dated('2026-09-06 10:00+02');
end
$f$;
create or replace function pg_temp.export(p_from date, p_to date) returns void language sql as $f$
  select pg_temp.command(format('select public.record_book_export_v1(%L, ''fec'', %L, %L, %L, 10, 1, 1)::text', pg_temp.u(10), p_from, p_to, repeat('a', 64)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the plain case ──
select is(pg_temp.sums('2026-10-01', '2026-10-31', 'EUR'), '10000 credited -2000 invoiced 12000 paid -5000 written_off -1000 14000',
  '100.00 owed, 120.00 billed, 20.00 credited, 50.00 paid and 10.00 written off: 140.00 owed');
select is(pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')), 'differences | clean clean clean clean differences',
  'the figures add up; no file has carried the period yet, so the whole is not clean');
select is(pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'exports'),
  'never_exported A1, never_exported A2, never_exported B1, never_exported B1-C', 'and each document of the period is named');
do $f$ begin perform pg_temp.export('2026-10-01', '2026-10-31'); end $f$;
select is(pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')), 'clean | clean clean clean clean clean',
  'once it is exported, the period is clean');
select is((pg_temp.checked('2026-10-01', '2026-10-31')::jsonb - 'read_at'), (pg_temp.checked('2026-10-01', '2026-10-31')::jsonb - 'read_at'),
  'nothing changed: the same answer twice, its digest included');
select ok((pg_temp.checked('2026-10-01', '2026-10-31')::jsonb ->> 'read_at')::timestamptz >= now()
          and pg_temp.checked('2026-10-01', '2026-10-31')::jsonb ->> 'digest' ~ '^[0-9a-f]{64}$',
  'the answer says when it was read and carries its digest');

-- ── everything else that moves an amount ──
select is(pg_temp.after('select pg_temp.paid_in_parts()', $q$ select pg_temp.sums('2026-08-01', '2026-08-31', 'EUR') || ' | ' || pg_temp.sums('2026-09-01', '2026-09-30', 'EUR') $q$),
  '0 credited -6000 invoiced 10000 paid -10000 refunded 1000 -5000 | -5000 invoiced 10000 refunded 2500 7500',
  'a credit note paid back in parts: each part counts in the month in which it was paid back');
select is(pg_temp.after('select pg_temp.paid_in_parts()', $q$ select pg_temp.sums('2026-09-01', '2026-09-30', 'EUR', 'unspent') $q$), '0 credited 500 500',
  'the part kept as credit is a credit of the customer, not money received');
select is(pg_temp.after('select pg_temp.paid_in_parts()', $q$ select concat_ws(' ', pg_temp.section('2026-08-01', '2026-08-31', 'receivables') ->> 'state',
                                                                 pg_temp.section('2026-09-01', '2026-09-30', 'receivables') ->> 'state') $q$),
  'clean clean', 'and both months add up');
select is(pg_temp.after('select pg_temp.paid_in_parts()', $q$ select pg_temp.entries(pg_temp.checked('2026-08-01', '2026-08-31'), 'exports') || ' | '
                                                                 || pg_temp.entries(pg_temp.checked('2026-09-01', '2026-09-05'), 'exports') $q$),
  'changed_after_export Z-C | none', 'a part paid back later for a day in August changes August, not the month in which it was recorded');
select is(pg_temp.sums('2026-11-01', '2026-11-30', 'EUR'),
  '14000 credited -3000 invoiced 20100 overpaid 100 paid -15800 refunded 1000 reopened 700 voided -500 16600',
  'November: a partial refund, a cancelled invoice, a payment undone, more paid than due; grouping two invoices moves nothing');
select is(pg_temp.sums('2026-11-01', '2026-11-30', 'EUR', 'unspent'), '0 applied -17200 credited 1000 freed 700 received 17450 1950',
  'the money not applied has its own line: 2.50 nobody applied, 7.00 freed again, 10.00 kept as a credit');
select is(pg_temp.sums('2026-11-01', '2026-11-30', 'JPY'), '0 invoiced 5000 5000', 'the yen has its own answer, in whole yen, added to nothing');
select is(pg_temp.sums('2026-12-01', '2026-12-31', 'EUR'), '16600 invoiced 1500 paid -1200 16900',
  'December opens with what November closed; the payment of half a minute past midnight in Paris is in December');
select is(pg_temp.sums('2026-12-01', '2026-12-31', 'EUR', 'unspent'), '1950 applied -1200 freed 400 received 1200 2350',
  'and the payment refused on 3 December is free again');
select is(pg_temp.sums('2026-11-30', '2026-11-30', 'EUR'), '17700 paid -1100 16600', 'the one of half a minute before midnight is on 30 November');
select is(pg_temp.section('2026-11-01', '2026-11-30', 'receivables') ->> 'state', 'clean', 'November adds up');
select is(pg_temp.section('2026-12-01', '2026-12-31', 'receivables') ->> 'state', 'clean', 'December too');
select is(pg_temp.section('2026-01-01', '2026-12-31', 'receivables') ->> 'state', 'clean', 'and the year');
select is((select string_agg(d::date::text, ' ') from generate_series('2026-09-01'::date, '2026-12-10'::date, interval '1 day') d
            where pg_temp.section(d::date, d::date, 'receivables') ->> 'state' <> 'clean'), null, 'and each single day of them');

-- the rarer ways an amount moves: what each does to the money not applied, and that both readings still agree
create or replace function pg_temp.december() returns text language sql as $f$
  select pg_temp.sums('2026-12-01', '2026-12-31', 'EUR', 'unspent') || ' ' || (pg_temp.section('2026-12-01', '2026-12-31', 'receivables') ->> 'state')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
-- the money that was moved keeps its description, so the move is found by its business and not by the name of the payment
select is(pg_temp.after($q$
    select pg_temp.command(format('select public.move_payment_credit_v1(%L, %L, ''theirs'', gen_random_uuid())::text', pg_temp.money('W'), pg_temp.u(12)));
    set local session_replication_role = replica;
    update public.ledger_credit_moves set created_datetime = '2026-12-10 10:00+01', moved_at = '2026-12-10 10:00+01' where workspace_id = pg_temp.u(10);
    set local session_replication_role = origin;
    select pg_temp.dated('2026-12-10 10:00+01');
  $q$, 'select pg_temp.december()'), '1950 applied -1200 freed 400 moved -250 received 1450 2350 clean', 'money moved to another customer leaves one and reaches the other');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    insert into public.bank_line_payment_reversals (workspace_id, company_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason,
                                                    request_id, actor_member_id, created_datetime)
    select le.workspace_id, le.company_id, gen_random_uuid(), le.id, gen_random_uuid(), le.member_id, le.amount_cents, 'r', gen_random_uuid(), pg_temp.u(11), '2026-12-10 10:00+01'
      from public.ledger_entries le where le.id = pg_temp.money('W');
    set local session_replication_role = origin;
  $q$, 'select pg_temp.december()'), '1950 applied -1200 freed 400 received 1200 reversed -250 2100 clean', 'a payment taken back from the bank line is gone');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    update public.invoices set period = '2026-01' where id = pg_temp.id('T');
    set local session_replication_role = origin;
  $q$, 'select pg_temp.december()'), '1950 applied -1200 freed 400 received 1200 2350 clean', 'an invoice of their month that does not hold them uses up no credit: 23.50 stays');
-- 2.50 nobody applied, 4.00 free again on 3 December and 7.00 free again in November, each a line of the invoice
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    update public.invoices set period = '2026-01', lines = '[{"kind": "payment", "label": "W", "amount_cents": -250},
      {"kind": "payment", "label": "P-J", "amount_cents": -400}, {"kind": "payment", "label": "P-U", "amount_cents": -700}]' where id = pg_temp.id('T');
    set local session_replication_role = origin;
  $q$, 'select pg_temp.december()'), '1950 applied -1200 deducted -1350 freed 400 received 1200 1000 clean', 'credits not assigned to an invoice, as they once were, are used up by the invoice that holds them');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    insert into public.events (id, workspace_id, company_id, type, action, actor_member_id, subject_member_id, payload, status, created_at, decided_at)
    select pg_temp.u(90), p.workspace_id, p.company_id, 'invoice_payment_reversed', 'created', pg_temp.u(11), pg_temp.u(11),
           jsonb_build_object('amount_cents', p.amount_cents, 'resolution', p.resolution, 'original_event_id', p.event_id), 'applied', '2026-12-10 10:00+01', '2026-12-10 10:00+01'
      from public.invoice_match_payments p where p.invoice_id = pg_temp.id('L1');
    insert into public.counter_payment_reversals (workspace_id, company_id, payment_receipt_id, reversal_receipt_id, invoice_id, payment_ledger_id, ledger_reversal_id,
                                                  reversal_event_id, amount_minor, request_id, actor_member_id, reversed_at)
    select p.workspace_id, p.company_id, gen_random_uuid(), gen_random_uuid(), p.invoice_id, p.payment_ledger_id, gen_random_uuid(), pg_temp.u(90), p.amount_cents,
           gen_random_uuid(), pg_temp.u(11), '2026-12-10 10:00+01' from public.invoice_match_payments p where p.invoice_id = pg_temp.id('L1');
    set local session_replication_role = origin;
    delete from public.invoice_match_payments where invoice_id = pg_temp.id('L1');
    delete from public.invoice_matches where invoice_id = pg_temp.id('L1');
    select pg_temp.dated('2026-12-10 10:00+01');
  $q$, $q$ select pg_temp.december() || ', ' || pg_temp.sums('2026-12-01', '2026-12-31', 'EUR') || ', November ' || (pg_temp.section('2026-11-01', '2026-11-30', 'receivables') ->> 'state') $q$),
  '1950 applied -1200 freed 1500 received 1200 reversed -1100 2350 clean, 16600 invoiced 1500 paid -1200 reopened 1100 18000, November clean',
  'a payment reversed at the till: its invoice is due again from that day, and the month before stays as it was');
select is(pg_temp.after($q$
    select pg_temp.receive('2026-12-10 10:00+01', 'P-O', 500, 13);
    insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(10), 'invoice_payment', 1);
    select pg_temp.command(format('select public.match_invoice(%L, %L, ''over_credit_note'', ''note'')::text', pg_temp.id('O'), pg_temp.money('P-O')));
    select pg_temp.dated('2026-12-10 10:00+01');
  $q$, $q$ select pg_temp.sums('2026-12-01', '2026-12-31', 'EUR') || ', ' || pg_temp.december() $q$),
  '16600 invoiced 1500 paid -1200 16900, 1950 applied -1700 credited 200 freed 400 received 1700 2550 clean', 'a payment that waits for approval is reserved and has paid nothing');

-- ── known and correct ──
select is(pg_temp.entries(pg_temp.checked('2026-12-01', '2026-12-31'), 'postings', 'known'), 'other_site O, tax_point_other_month T',
  'an invoice of another site and a tax due when it is paid are named as correct');
select is(pg_temp.section('2026-12-01', '2026-12-31', 'postings') ->> 'state', 'clean', 'and are no difference');
select is(pg_temp.entries(pg_temp.checked('2026-12-01', '2026-12-31'), 'receivables', 'known'), 'other_site 0+300<>300',
  'what other sites have billed is said beside the receivables, which are the customers'' whole accounts');
select is(pg_temp.after($q$
    select pg_temp.pay('2026-12-10 10:00+01', 'T', 1200, 'exact', 13);
    set local session_replication_role = replica;
    insert into public.vat_declarations (workspace_id, company_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count, submitted_at)
    select pg_temp.u(10), s.company_id, '2026-12-01', '2026-12-31', 'filed', '[]', 0, 0, 'EUR', 0, now() from public.sites s where s.id = pg_temp.u(21);
    set local session_replication_role = origin;
  $q$, $q$ select pg_temp.entries(pg_temp.checked('2027-01-01', '2027-01-31'), 'postings', 'known') || ' ' || (pg_temp.section('2027-01-01', '2027-01-31', 'postings') ->> 'state') $q$),
  'late_vat_correction T clean', 'a tax that a filed return left out is named as a late correction, and is no difference');

-- ── each damage prevents clean, and names its document ──
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    delete from public.ledger_entries where id = pg_temp.money('P-A1');
    set local session_replication_role = origin;
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) || ': ' || pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'receivables') $q$),
  'differences | differences clean clean clean clean: does_not_add_up A1 6000+0<>4000',
  'a payment gone from the ledger: its invoice reads as paid and no money stands behind it');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    update public.invoice_match_payments set amount_cents = amount_cents * 2 where invoice_id = pg_temp.id('A1');
    set local session_replication_role = origin;
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) || ': ' || pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'receivables') $q$),
  'differences | differences clean clean differences clean: does_not_add_up A1 6000+-4000<>4000, does_not_add_up P-A1 0+-2000<>0',
  'an allocation doubled behind the history: the invoice and the payment are both named');
select is(pg_temp.after($q$
    alter table public.invoice_match_payments disable trigger user;
    alter table public.invoice_match_payments enable trigger invoice_match_payments_history;
    update public.invoice_match_payments set amount_cents = amount_cents * 2 where invoice_id = pg_temp.id('A1');
    select pg_temp.dated('2026-10-12 10:00+02');
  $q$, $q$ select pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'receivables') || ' / ' || (pg_temp.section('2026-10-01', '2026-10-31', 'checks') ->> 'state') $q$),
  'does_not_add_up P-A1 0+-2000<>0 / differences', 'doubled where the history saw it too: the payment gives out more than it brought');
select is(pg_temp.after($q$
    create or replace function public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date) returns jsonb
    language plpgsql stable security definer set search_path = public as 'begin raise exception ''the chart cannot be read''; end';
  $q$, $q$ select pg_temp.states(c) || ' ' || (c::jsonb #>> '{postings,reason}') from (select pg_temp.checked('2026-10-01', '2026-10-31') as c) x $q$),
  'unavailable | clean unavailable clean clean clean the chart cannot be read', 'a section that fails says why, the others still answer');
select is(pg_temp.after($q$
    create or replace function public.customer_statement_items_of(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamptz)
    returns table(member_id uuid, currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamptz, sort_key text, line jsonb)
    language plpgsql stable security definer set search_path = public as 'begin raise exception ''no history''; end';
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) $q$),
  'unavailable | unavailable clean clean clean clean', 'the receivables too');
select is(pg_temp.after($q$
    create or replace function public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date) returns jsonb
    language plpgsql stable security definer set search_path = public as 'begin raise exception ''no such issuer'' using errcode = ''DKA03''; end';
    create or replace function public.reconcile_workspace(p_workspace_id uuid) returns table("check" text, subject uuid, detail text)
    language plpgsql security definer set search_path = public as 'begin perform 1 / 0; perform * from public.gone; end';
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) $q$),
  'unavailable | clean unavailable clean unavailable clean', 'a refusal by a rule of the business, or a wrong value, is a reason too');
select is(pg_temp.after($q$
    create or replace function public.reconcile_workspace(p_workspace_id uuid) returns table("check" text, subject uuid, detail text)
    language plpgsql security definer set search_path = public as 'begin raise exception ''not reconciled''; end';
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) $q$),
  'unavailable | clean clean clean unavailable clean', 'and the checks');
select is(pg_temp.after($q$
    create or replace function public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date) returns jsonb
    language plpgsql stable security definer set search_path = public as 'begin raise exception ''no'' using errcode = ''DKN01''; end';
  $q$, $q$ select pg_temp.checked('2026-10-01', '2026-10-31') $q$),
  'ERR DKN01', 'a refusal of access inside a section is a refusal of the whole, never an unavailable section');

-- a change after the reading
select set_config('t.before', pg_temp.checked('2026-10-01', '2026-10-31')::jsonb ->> 'digest', true);
select is(pg_temp.after($q$
    select pg_temp.receive('2026-10-30 10:00+01', 'late', 100);
  $q$, $q$ select ((pg_temp.checked('2026-10-01', '2026-10-31')::jsonb ->> 'digest') <> current_setting('t.before'))::text $q$),
  'true', 'money recorded since: the digest is another one');
do $f$
begin
  set local session_replication_role = replica;
  update public.book_exports set exported_at = '2026-11-01 09:00+01' where workspace_id = pg_temp.u(10);
  set local session_replication_role = origin;
end
$f$;
select is(pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')), 'clean | clean clean clean clean clean', 'exported on 1 November, October is clean');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    update public.invoices set voided_at = '2026-11-02 10:00+01' where id = pg_temp.id('B1');
    set local session_replication_role = origin;
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) || ': ' || pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'exports') $q$),
  'differences | clean clean clean clean differences: changed_after_export B1', 'an invoice cancelled after the export: the file still holds it');
select is(pg_temp.after($q$
    select pg_temp.pay('2026-11-03 10:00+01', 'B1', 5000, 'under_accepted');
  $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) $q$),
  'clean | clean clean clean clean clean', 'a payment of November on an October invoice changes nothing of October');

-- ── the postings ──
select is(pg_temp.after($q$ delete from public.book_mappings where issuer_site_id = pg_temp.u(21) and role = 'revenue' $q$,
    $q$ select pg_temp.section('2026-10-01', '2026-10-31', 'postings') ->> 'state' || ' ' || pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'postings') $q$),
  'differences blocked revenue', 'what blocks the books is a difference, by its name');
select is(pg_temp.after($q$
    set local session_replication_role = replica;
    update public.invoices set vat_totals = '[{"percent": 20, "category": "S", "gross_cents": 11, "net_cents": 10, "vat_cents": 1}]' where id = pg_temp.id('B1');
    set local session_replication_role = origin;
  $q$, $q$ select pg_temp.entries(pg_temp.checked('2026-10-01', '2026-10-31'), 'postings') $q$),
  'no_posting B1', 'an invoice whose tax lines do not make its total has no posting: it is named once');

-- ── the money of a provider, and the checks of the business ──
create or replace function pg_temp.captured(p_at timestamptz) returns void language sql as $f$
  insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, reference, status, created_at)
  values (pg_temp.u(10), pg_temp.u(12), 'stripe', 'ghost', '2026-10', 12300, 'EUR', 'PAY-GHOST', 'captured', p_at)
$f$;
select is(pg_temp.after($q$ select pg_temp.captured('2026-10-31 23:59:30+01') $q$,
    $q$ select pg_temp.states(c) || ': ' || pg_temp.entries(c, 'provider') || ' / ' || split_part(pg_temp.entries(c, 'checks'), ' ', 1)
          from (select pg_temp.checked('2026-10-01', '2026-10-31') as c) x $q$),
  'differences | clean clean differences differences clean: captured_not_credited PAY-GHOST / captured_payment_uncredited',
  'money the provider took and no ledger entry has');
select is(pg_temp.after($q$ select pg_temp.captured('2026-11-01 00:00:30+01') $q$, $q$ select pg_temp.states(pg_temp.checked('2026-10-01', '2026-10-31')) $q$),
  'clean | clean clean clean clean clean', 'a minute later it is November''s');

-- ── what is not logged is not known ──
select is(pg_temp.after($q$ update public.workspaces set feature_flags = feature_flags || '{"accountingPeriods": false}' where id = pg_temp.u(10) $q$,
    $q$ select pg_temp.states(c) || ' ' || (c::jsonb #>> '{exports,reason}') from (select pg_temp.checked('2026-10-01', '2026-10-31') as c) x $q$),
  'unavailable | clean clean clean clean unavailable exports_not_logged', 'without a log of the exports nothing is said about them');

-- ── who may ask, and for what ──
select is(pg_temp.checked('2026-10-01', '2026-10-31', 2), 'ERR DKN01', 'a member without the right to read finances is refused');
select is(pg_temp.checked('2026-10-01', '2026-10-31', 4), 'ERR DKN01', 'and a stranger');
select is(pg_temp.checked('2026-10-01', '2026-10-31', 1, true), 'ERR DKN01', 'and an assistant''s delegated session');
select ok(not has_function_privilege('anon', 'public.period_check_v1(uuid, uuid, date, date)', 'execute'), 'nobody asks without signing in');
select is(pg_temp.checked('2026-10-31', '2026-10-01'), 'ERR DKN02', 'a period ends after it starts');
select is(pg_temp.run_as(1, format('select public.period_check_v1(%L, %L, ''2026-10-01'', ''2026-10-31'')::text', pg_temp.u(10), pg_temp.u(99))),
  'ERR DKA03', 'the issuer is a site of the business');
select is((select provolatile::text from pg_proc where oid = 'public.period_check_v1(uuid, uuid, date, date)'::regprocedure), 's', 'it writes nothing');
select is(pg_temp.section('2026-10-01', '2026-10-31', 'receivables') ->> 'reconstructed_before', 'true',
  'a period before the history of the matches says it is rebuilt from the records');

select * from finish();
rollback;
