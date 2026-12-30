-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- Tax due on payment (France): an invoice paid on two days is declared in two months, each with its own part.
begin;
select plan(15);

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
        '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingPeriods": true, "onlinePayments": true, "vatManagement": true, "vatDeclarations": true, "bankImport": true}');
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


  -- 60.00 in November, 40.00 in December
  perform pg_temp.bill('2026-11-02 10:00+01', 'C', 10000, 13, null, 'EUR', null, '[{"percent": 20, "category": "S", "gross_cents": 10000, "net_cents": 8333, "vat_cents": 1667}]');
  perform pg_temp.pay('2026-11-15 10:00+01', 'C', 6000, 'under_accepted', 13);
  -- two invoices grouped into one, 30.00 in November, 70.00 in December
  perform pg_temp.bill('2026-11-03 10:00+01', 'S1', 6000, 12, null, 'EUR', null, '[{"percent": 20, "category": "S", "gross_cents": 6000, "net_cents": 5000, "vat_cents": 1000}]');
  perform pg_temp.bill('2026-11-03 11:00+01', 'S2', 4000, 12, null, 'EUR', null, '[{"percent": 20, "category": "S", "gross_cents": 4000, "net_cents": 3333, "vat_cents": 667}]');
  perform pg_temp.bill('2026-11-04 10:00+01', 'S', 10000, 12);
  set local session_replication_role = replica;
  update public.invoices set kind = 'settlement', settles = jsonb_build_array(
    jsonb_build_object('invoice_id', pg_temp.id('S1'), 'number', 'S1', 'total_cents', 6000),
    jsonb_build_object('invoice_id', pg_temp.id('S2'), 'number', 'S2', 'total_cents', 4000)) where id = pg_temp.id('S');
  update public.invoices set settled_by_invoice_id = pg_temp.id('S') where id in (pg_temp.id('S1'), pg_temp.id('S2'));
  set local session_replication_role = origin;
  perform pg_temp.pay('2026-11-16 10:00+01', 'S', 3000, 'under_accepted');
end
$f$;
create or replace function pg_temp.declared(p_from date, p_to date, p_docs text[]) returns bigint language sql as $f$
  select coalesce(sum(a.gross_cents), 0)::bigint from public.vat_return_amounts(pg_temp.u(10), p_from, p_to) a
   where a.invoice_id in (select pg_temp.id(n) from unnest(p_docs) n)
$f$;
create or replace function pg_temp.second_payments() returns void language plpgsql as $f$
begin
  perform pg_temp.receive('2026-12-06 10:00+01', 'P-C2', 4000, 13);
  perform pg_temp.command(format('select public.match_invoice(%L, %L, ''exact'', '''')::text', pg_temp.id('C'), pg_temp.money('P-C2')));
  perform pg_temp.receive('2026-12-06 10:00+01', 'P-S2', 7000, 12);
  perform pg_temp.command(format('select public.match_invoice(%L, %L, ''exact'', '''')::text', pg_temp.id('S'), pg_temp.money('P-S2')));
  perform pg_temp.dated('2026-12-06 10:00+01');
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.declared('2026-11-01','2026-11-30','{C}'), 6000::bigint, 'one invoice, before the second payment: November 60.00');
select is(pg_temp.declared('2026-11-01','2026-11-30','{S1,S2}'), 3000::bigint, 'grouped, before the second payment: November 30.00');
-- November is filed before the second payment, then it is undone: what December then declares, corrections included
create or replace function pg_temp.returned(p_from date, p_to date, p_docs text[]) returns text language sql as $f$
  select coalesce(sum(a.gross_cents) filter (where not a.correction), 0) || ' ' || coalesce(sum(a.gross_cents) filter (where a.correction), 0)
    from public.vat_return_lines(pg_temp.u(10), p_from, p_to) a where a.invoice_id in (select pg_temp.id(n) from unnest(p_docs) n)
$f$;
create or replace function pg_temp.filed_first() returns void language plpgsql as $f$
begin
  update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(10);
  perform pg_temp.command(format('select public.save_vat_declaration(%L, ''2026-11-01'', ''2026-11-30'')::text', pg_temp.u(10)));
  perform pg_temp.command(format('select public.mark_vat_declaration_submitted(%L, ''manual'', ''N'')::text',
    (select id from public.vat_declarations where workspace_id = pg_temp.u(10) and period_start = '2026-11-01')));
  perform pg_temp.second_payments();
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.after('select pg_temp.filed_first()', $q$ select pg_temp.returned('2026-12-01','2026-12-31','{C}') $q$), '4000 0', 'November filed: December declares 40.00 and corrects nothing');
select is(pg_temp.after('select pg_temp.filed_first()', $q$ select pg_temp.returned('2026-12-01','2026-12-31','{S1,S2}') $q$), '7000 0', 'grouped, November filed: December declares 70.00 and corrects nothing');
do $x$ begin perform pg_temp.second_payments(); end $x$;
select is((select string_agg(a.tax_point || ' ' || a.gross_cents, ', ' order by a.tax_point, a.gross_cents) from public.vat_return_amounts(pg_temp.u(10), '2026-01-01','2026-12-31') a where a.invoice_id = pg_temp.id('C')), '2026-11-15 6000, 2026-12-06 4000', 'the days of the one invoice');
select is((select string_agg(a.tax_point || ' ' || a.gross_cents, ', ' order by a.tax_point, a.gross_cents) from public.vat_return_amounts(pg_temp.u(10), '2026-01-01','2026-12-31') a where a.invoice_id in (pg_temp.id('S1'), pg_temp.id('S2'))), '2026-11-16 3000, 2026-12-06 3000, 2026-12-06 4000', 'the days of the grouped ones');
select is((select rule from public.vat_tax_point_basis('FR', null)), 'receipt', 'the tax is due on payment here');
select is(pg_temp.declared('2026-11-01','2026-11-30','{C}'), 6000::bigint, 'one invoice, after it: November still 60.00');
select is(pg_temp.declared('2026-12-01','2026-12-31','{C}'), 4000::bigint, 'and December 40.00');
select is(pg_temp.declared('2026-11-01','2026-11-30','{S1,S2}'), 3000::bigint, 'grouped, after it: November still 30.00');
select is(pg_temp.declared('2026-12-01','2026-12-31','{S1,S2}'), 7000::bigint, 'and December 70.00');
select is(pg_temp.declared('2026-01-01','2026-12-31','{C}'), 10000::bigint, 'the year: 100.00');
select is(pg_temp.declared('2026-01-01','2026-12-31','{S1,S2}'), 10000::bigint, 'the year, grouped: 100.00');
-- the export dates the tax of a grouping's invoices from the grouping's own payments
select is((select string_agg(e ->> 'amount_cents', ', ' order by e ->> 'matched_at') from jsonb_array_elements(
    pg_temp.run_as(1, format('select public.accounting_source_snapshot_v1(%L, ''2026-01-01'', ''2026-12-31'')::text', pg_temp.u(10)))::jsonb -> 'instalments') e
   where (e ->> 'invoice_id')::uuid = (select i.settled_by_invoice_id from public.invoices i where i.id = pg_temp.id('S1'))), '3000, 7000', 'the snapshot sends each payment of the grouping');
-- Both months filed after the second payment while a grouping's tax was all dated on its last day: November held nothing
-- of it, December the whole 100.00. The return after them corrects both.
create or replace function pg_temp.filed_late() returns void language plpgsql as $f$
declare r record;
begin
  update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(10);
  -- December is filed in January, once it is over: filing closes its period
  update public.workspaces set feature_flags = feature_flags || '{"systemDate": true}' where id = pg_temp.u(10);
  insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(10), '2027-01-05 10:00+01', '2027-01-05 10:00+01', pg_temp.u(1));
  perform set_config('deskilo.clock', '', true);
  for r in select * from (values ('2026-11-01'::date, '2026-11-30'::date), ('2026-12-01', '2026-12-31')) x(a, b) loop
    perform pg_temp.command(format('select public.save_vat_declaration(%L, %L, %L)::text', pg_temp.u(10), r.a, r.b));
    perform pg_temp.command(format('select public.mark_vat_declaration_submitted(%L, ''manual'', ''N'')::text',
      (select id from public.vat_declarations where workspace_id = pg_temp.u(10) and period_start = r.a)));
  end loop;
  -- the filed lines as the former rule wrote them
  set local session_replication_role = replica;
  delete from public.vat_return_entries e where e.workspace_id = pg_temp.u(10) and e.invoice_id in (pg_temp.id('S1'), pg_temp.id('S2'));
  insert into public.vat_return_entries (workspace_id, company_id, declaration_id, direction, invoice_id, tax_point, percent, category, credit_note, correction, gross_cents, net_cents)
  select d.workspace_id, d.company_id, d.id, 'output', pg_temp.id(x.n), '2026-12-06', 20, 'S', false, false, x.gross, x.net
    from public.vat_declarations d cross join (values ('S1', 6000, 5000), ('S2', 4000, 3333)) x(n, gross, net)
   where d.workspace_id = pg_temp.u(10) and d.period_start = '2026-12-01';
  set local session_replication_role = origin;
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.after('select pg_temp.filed_late()', $q$ select string_agg(x.day || ' ' || x.cents, ', ' order by x.day) from (
    select a.tax_point as day, sum(a.gross_cents) as cents from public.vat_return_lines(pg_temp.u(10), '2027-01-01','2027-01-31') a
     where a.correction and a.invoice_id in (pg_temp.id('S1'), pg_temp.id('S2')) group by 1) x $q$),
  '2026-11-16 3000, 2026-12-06 -3000', 'both months filed under the former rule: the next return adds 30.00 to November and takes 30.00 from December');
select * from finish();
rollback;
