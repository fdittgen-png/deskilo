-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An accounting file of 300 paid invoices beside as many bank movements: every invoice has the facts of the movement that paid it,
-- alone or together with others, and the file is there in a second or two. Before 1591 it took about 40. What the facts are in each
-- case (several movements, a refund in parts, a stale line) is tested in 330, 977 and 1377.
begin;
select plan(5);

-- the rows go in without their triggers, except the stamp of the system columns
alter table public.invoices enable always trigger zz_system_columns_stamp;
alter table public.ledger_entries enable always trigger zz_system_columns_stamp;
alter table public.invoice_matches enable always trigger zz_system_columns_stamp;
alter table public.invoice_match_payments enable always trigger zz_system_columns_stamp;
alter table public.bank_statement_lines enable always trigger zz_system_columns_stamp;
alter table public.bank_line_receipts enable always trigger zz_system_columns_stamp;

-- of three invoices one is paid by a movement of its own, one by a movement that pays two customers, one in cash
create temp table paid on commit drop as
select i, md5('invoice' || i)::uuid as invoice, md5('payment' || i)::uuid as payment, md5('line' || i)::uuid as line, i % 3 as way,
       timestamptz '2026-03-02 10:00+00' + make_interval(days => i % 200) as at
  from generate_series(1, 300) i;

create function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid := '00000000-0000-4000-8000-00000159400a';
  ws uuid; m uuid; st uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'books@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Books', 'FR', 'EUR', 'Europe/Paris', u) returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin) values (ws, u, true, true) returning id into m;
  set local session_replication_role = replica;
  insert into public.invoices (id, workspace_id, member_id, number, issued_at, total_cents, currency, issuer_member_id, title, lines,
                               member_name, workspace_name, issuer_name, signature)
  select invoice, ws, m, 'F' || lpad(i::text, 6, '0'), at, 12000, 'EUR', m, 'Invoice', '[]', 'Ana', 'Books', 'Flo', 's' || i from paid;
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select payment, ws, m, 'credit', 'payment', 12000, 'Transfer', to_char(at, 'YYYY-MM'), at::date from paid;
  insert into public.invoice_matches (workspace_id, invoice_id, payment_ledger_id, matched_at, paid_cents, resolution)
  select ws, invoice, payment, at, 12000, 'exact' from paid;
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, matched_at, resolution)
  select ws, invoice, payment, 12000, at, 'exact' from paid;
  -- as many movements as invoices: those of the third way are nobody's
  insert into public.bank_statement_lines (id, workspace_id, statement_id, account, position, booking_date, value_date, amount_cents,
                                           currency, line_hash, movement_hash, reference, payment_ledger_id)
  select line, ws, st, 'FR7630006000011234567890189', i, at::date, at::date + 1, 12000, 'EUR', lpad(i::text, 64, '0'), lpad(i::text, 64, '0'),
         'F' || i, case when way = 0 then payment end from paid;
  insert into public.bank_line_receipts (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, actor_member_id)
  select ws, l.line, p.payment, m, 6000, m from paid p join paid l on l.way = 1 and l.i = p.i - case when p.i % 2 = 0 and p.i > 3 then 3 else 0 end
   where p.way = 1;
  set local session_replication_role = origin;
  perform set_config('books.ws', ws::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', u::text, 'role', 'authenticated')::text, true);
end;
$seed$;
select pg_temp.seed();
analyze public.invoices, public.ledger_entries, public.invoice_matches, public.invoice_match_payments, public.bank_statement_lines, public.bank_line_receipts;
grant select on paid to authenticated;

create function pg_temp.file() returns void language plpgsql as $file$
declare v_from timestamptz := clock_timestamp();
begin
  perform set_config('books.file', public.accounting_source_snapshot_v1(current_setting('books.ws')::uuid, '2026-01-01', '2026-12-31')::text, true);
  perform set_config('books.ms', ceil(extract(epoch from clock_timestamp() - v_from) * 1000)::text, true);
end;
$file$;
create function pg_temp.said(p_way int) returns text language sql as $$
  select concat_ws('/', count(*), count(m ->> 'value_date'), count(*) filter (where (m ->> 'value_date')::date = l.at::date + 1 and m ->> 'bank_reference' = 'F' || l.i))
    from jsonb_array_elements(current_setting('books.file')::jsonb -> 'matches') m
    join paid p on p.invoice = (m ->> 'invoice_id')::uuid
    join paid l on l.i = p.i - case when p.way = 1 and p.i % 2 = 0 and p.i > 3 then 3 else 0 end
   where p.way = p_way;
$$;
grant execute on all functions in schema pg_temp to authenticated;
set local role authenticated;
select pg_temp.file();

select is(current_setting('books.file')::jsonb #>> '{totals,matches,count}', '300', 'the file holds every match');
select is(pg_temp.said(0), '100/100/100', 'an invoice paid by a movement of its own has its day and its reference');
select is(pg_temp.said(1), '100/100/100', 'one paid together with another by one movement has those of that movement');
select is(pg_temp.said(2), '100/0/0', 'one paid in cash has none');
select cmp_ok(current_setting('books.ms')::int, '<', 10000, 'and the file is there long before a request ends (the ceiling is loose on purpose)');

reset role;
select * from finish();
rollback;
