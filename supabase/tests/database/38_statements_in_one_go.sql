-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The statements of many customers, read in one go, say what the statement of each one says, row for row; and the check of a
-- period answers as it did when it read the customers one after the other. 64 customers, four of each kind: paid, paid in
-- part, credited, covered by a credit note, cancelled, grouped, written off, paid back, overpaid with a credit kept, money
-- moved to another customer, a payment that waits, one undone, one reversed at the till, one of the time before payments were
-- assigned, a second currency on a second site paid with another customer's money, a cancelled rental.
-- The last part puts the functions as they were before 1409 back in place and asks everything again. When what stands on a
-- statement changes on purpose, that part goes and the first one stays.
begin;
select plan(13);

do $f$
declare t text;
begin
  foreach t in array array['members', 'invoices', 'ledger_entries', 'events', 'invoice_matches', 'invoice_match_payments', 'invoice_match_history', 'credit_note_refunds',
                           'ledger_credit_moves', 'counter_payment_reversals', 'bank_line_payment_reversals', 'reservation_charges'] loop
    execute format('alter table public.%I enable always trigger zz_system_columns_stamp', t);
  end loop;
end
$f$;
alter table public.invoice_matches enable always trigger invoice_matches_history;
alter table public.invoice_match_payments enable always trigger invoice_match_payments_history;

-- one identifier per name; ws, site, annex, me and user are names like any other
create function pg_temp.id(p_name text) returns uuid language sql immutable as $f$ select md5('38 ' || p_name)::uuid $f$;
create function pg_temp.bill(p_customer int, p_name text, p_at timestamptz, p_cents int, p_credits text default null, p_currency text default 'EUR',
                             p_site text default 'site', p_period text default null, p_kind text default 'full')
returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                               issuer_name, signature, period, kind, issued_at, credit_of_invoice_id, site_id)
  values (pg_temp.id(p_name || p_customer), pg_temp.id('ws'), pg_temp.id('customer' || p_customer), pg_temp.id('me'), p_name || p_customer, 'T', '[]',
          p_cents, p_currency, 'C', 'W', 'O', 'sig', p_period, p_kind, p_at, pg_temp.id(p_credits || p_customer), pg_temp.id(p_site))
$f$;
create function pg_temp.credit(p_customer int, p_name text, p_at timestamptz, p_cents int, p_category text default 'payment', p_mode text default 'explicit')
returns void language sql as $f$
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, created_at, allocation_mode)
  values (pg_temp.id(p_name || p_customer), pg_temp.id('ws'), pg_temp.id('customer' || p_customer), 'credit', p_category, p_cents, p_name || p_customer,
          '2026-10', p_at, p_mode)
$f$;
-- the payment p_money of p_payer pays the invoice p_invoice of p_customer; what it kept as a credit is p_kept
create function pg_temp.apply(p_customer int, p_invoice text, p_payer int, p_money text, p_at timestamptz, p_cents int, p_resolution text,
                              p_kept text default null, p_event uuid default null)
returns void language sql as $f$
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, matched_at, credit_ledger_id, event_id)
  values (pg_temp.id('ws'), pg_temp.id(p_invoice || p_customer), pg_temp.id(p_money || p_payer), p_cents, p_resolution, '', 'O', p_at,
          pg_temp.id(p_kept || p_customer), p_event);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name, matched_at, event_id)
  values (pg_temp.id('ws'), pg_temp.id(p_invoice || p_customer), p_cents, p_resolution, '', case when p_event is null then 'confirmed' else 'pending' end,
          pg_temp.id(p_money || p_payer), 'O', p_at, p_event)
$f$;

create function pg_temp.seed() returns void language plpgsql as $seed$
declare
  c int;
  v_event uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values (pg_temp.id('user'), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'many@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (pg_temp.id('ws'), 'Many', 'FR', 'EUR', 'Europe/Paris', pg_temp.id('user'),
          '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingPeriods": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.id('me'), pg_temp.id('ws'), pg_temp.id('user'), true, true, 'active');
  insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values
    (pg_temp.id('site'), pg_temp.id('ws'), 'Main', '111', 'FR', true), (pg_temp.id('annex'), pg_temp.id('ws'), 'Annex', '222', 'FR', false);

  set local session_replication_role = replica;
  insert into public.members (id, workspace_id, status, person_id)
  select pg_temp.id('customer' || i), pg_temp.id('ws'), 'customer', pg_temp.id('person' || i) from generate_series(1, 65) i;
  for c in 1..64 loop
    -- everybody owes an invoice of September and is billed again in October
    perform pg_temp.bill(c, 'A', '2026-09-15 10:00+02', 10000 + c);
    perform pg_temp.bill(c, 'B', '2026-10-15 10:00+02', 5000 + c, p_period => '2026-10');
    case c % 16
      when 0 then
        perform pg_temp.credit(c, 'P', '2026-10-01 10:00+02', 10000 + c);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-01 10:00+02', 10000 + c, 'exact');
      when 1 then
        perform pg_temp.credit(c, 'P', '2026-10-05 10:00+02', 4000);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-05 10:00+02', 4000, 'under_accepted');
        -- a second part waits for approval and has paid nothing yet
        v_event := pg_temp.id('event' || c);
        insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
        values (v_event, pg_temp.id('ws'), 'invoice_payment', 'created', pg_temp.id('me'), pg_temp.id('me'), '{}', 'pending', '2026-10-25 10:00+01');
        perform pg_temp.credit(c, 'P2', '2026-10-25 10:00+01', 2000);
        insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, matched_at, event_id)
        values (pg_temp.id('ws'), pg_temp.id('A' || c), pg_temp.id('P2' || c), 2000, 'under_accepted', '', 'O', '2026-10-25 10:00+01', v_event);
        perform public.invoice_match_history_write(pg_temp.id('ws'), 'event', v_event, pg_temp.id('A' || c), 'status', '{"status": "pending"}');
      when 2 then
        perform pg_temp.bill(c, 'N', '2026-10-08 10:00+02', -3000, 'A');
      when 3 then
        perform pg_temp.credit(c, 'P', '2026-10-05 10:00+02', 7000 + c);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-05 10:00+02', 7000 + c, 'under_accepted');
        perform pg_temp.bill(c, 'N', '2026-10-08 10:00+02', -3000, 'A');
      when 4 then
        update public.invoices set voided_at = '2026-10-09 10:00+02' where id = pg_temp.id('A' || c);
      when 5 then
        perform pg_temp.bill(c, 'S', '2026-10-20 10:00+02', 15000 + 2 * c, p_kind => 'settlement');
        update public.invoices set settled_by_invoice_id = pg_temp.id('S' || c) where id in (pg_temp.id('A' || c), pg_temp.id('B' || c));
      when 6 then
        -- the credit note is used up by the write-off of its invoice
        perform pg_temp.credit(c, 'P', '2026-10-03 10:00+02', 6000);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-03 10:00+02', 6000, 'under_accepted');
        perform pg_temp.bill(c, 'N', '2026-10-06 10:00+02', -1000, 'A');
        update public.invoice_matches set writeoff_at = '2026-10-20 10:00+02' where invoice_id = pg_temp.id('A' || c);
      when 7 then
        -- 5.00 of a credit note of 20.00 paid back
        perform pg_temp.credit(c, 'P', '2026-10-01 10:00+02', 10000 + c);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-01 10:00+02', 10000 + c, 'exact');
        perform pg_temp.bill(c, 'N', '2026-10-06 10:00+02', -2000, 'A');
        insert into public.credit_note_refunds (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, ledger_id)
        values (pg_temp.id('ws'), pg_temp.id('N' || c), pg_temp.id('customer' || c), 500, '2026-10-12 10:00+02', 'transfer', 'confirmed', pg_temp.id('O' || c));
        insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, created_at)
        values (pg_temp.id('O' || c), pg_temp.id('ws'), pg_temp.id('customer' || c), 'charge', 'adjustment', 500, 'O' || c, '2026-10', '2026-10-12 10:00+02');
        insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, by_name, matched_at)
        values (pg_temp.id('ws'), pg_temp.id('N' || c), 500, 'refunded', '', 'confirmed', 'O', '2026-10-12 10:00+02');
      when 8 then
        -- 15.00 too much; 20.00 kept as a credit two days later, so 5.00 is due again; the credit is partly spent on the next invoice
        perform pg_temp.credit(c, 'P', '2026-10-01 10:00+02', 11500 + c);
        perform pg_temp.credit(c, 'K', '2026-10-03 10:00+02', 2000, 'adjustment');
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-01 10:00+02', 11500 + c, 'over_credit_note', 'K');
        perform pg_temp.apply(c, 'B', c, 'K', '2026-10-18 10:00+02', 900, 'under_accepted');
      when 9 then
        -- money on account, moved to the next customer
        perform pg_temp.credit(c, 'P', '2026-09-20 10:00+02', 2500);
        perform pg_temp.credit(c, 'X', '2026-10-10 10:00+02', 2500, 'adjustment');
        perform pg_temp.credit(c + 1, 'M', '2026-10-10 10:00+02', 2500, 'adjustment');
        insert into public.ledger_credit_moves (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id, to_member_id, amount_cents,
                                                reason, request_id, actor_member_id, moved_at)
        values (pg_temp.id('ws'), pg_temp.id('P' || c), pg_temp.id('X' || c), pg_temp.id('M' || c + 1), pg_temp.id('customer' || c), pg_temp.id('customer' || c + 1),
                2500, 'theirs', gen_random_uuid(), pg_temp.id('me'), '2026-10-10 10:00+02');
      when 10 then
        -- waits from 25 October, approved on 3 November
        v_event := pg_temp.id('event' || c);
        insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
        values (v_event, pg_temp.id('ws'), 'invoice_payment', 'created', pg_temp.id('me'), pg_temp.id('me'), '{}', 'pending', '2026-10-25 10:00+01');
        perform pg_temp.credit(c, 'P', '2026-10-25 10:00+01', 10000 + c);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-25 10:00+01', 10000 + c, 'exact', p_event => v_event);
        update public.events set status = 'confirmed', decided_at = '2026-11-03 10:00+01' where id = v_event;
        update public.invoice_matches set status = 'confirmed' where event_id = v_event;
        perform public.invoice_match_history_write(pg_temp.id('ws'), 'event', v_event, pg_temp.id('A' || c), 'status', '{"status": "confirmed"}');
      when 11 then
        -- undone ten days later, and the payment taken back from its bank line in November
        perform pg_temp.credit(c, 'P', '2026-10-02 10:00+02', 10000 + c);
        perform pg_temp.apply(c, 'A', c, 'P', '2026-10-02 10:00+02', 10000 + c, 'exact');
        delete from public.invoice_match_payments where invoice_id = pg_temp.id('A' || c);
        delete from public.invoice_matches where invoice_id = pg_temp.id('A' || c);
        insert into public.bank_line_payment_reversals (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason, request_id,
                                                        actor_member_id)
        values (pg_temp.id('ws'), gen_random_uuid(), pg_temp.id('P' || c), gen_random_uuid(), pg_temp.id('customer' || c), 10000 + c, 'r', gen_random_uuid(),
                pg_temp.id('me'));
      when 12 then
        perform pg_temp.credit(c, 'P', '2026-10-02 10:00+02', 10000 + c);
        insert into public.counter_payment_reversals (workspace_id, payment_receipt_id, reversal_receipt_id, invoice_id, payment_ledger_id, ledger_reversal_id,
                                                      reversal_event_id, amount_minor, request_id, actor_member_id, reversed_at)
        values (pg_temp.id('ws'), gen_random_uuid(), gen_random_uuid(), pg_temp.id('A' || c), pg_temp.id('P' || c), gen_random_uuid(), gen_random_uuid(), 10000 + c,
                gen_random_uuid(), pg_temp.id('me'), '2026-10-22 10:00+02');
      when 13 then
        -- used up by the next invoice of its month, which holds it: a line below zero with its wording. Without that line the
        -- payment stays on the account, and the functions as they were before 1409, which looked at the month alone, answer otherwise.
        perform pg_temp.credit(c, 'P', '2026-10-02 10:00+02', 3000, p_mode => 'legacy');
        update public.invoices set lines = jsonb_build_array(jsonb_build_object('kind', 'subscription', 'label', 'Fee', 'amount_cents', 8000 + c),
                                                             jsonb_build_object('kind', 'payment', 'label', 'P' || c, 'amount_cents', -3000))
         where id = pg_temp.id('B' || c);
      when 14 then
        perform pg_temp.bill(c, 'Y', '2026-09-18 10:00+02', 700 + c, null, 'JPY', 'annex');
        perform pg_temp.bill(c, 'Z', '2026-10-18 10:00+02', 800 + c, null, 'JPY', 'annex');
        perform pg_temp.bill(c, 'E', '2026-10-02 10:00+02', 900 + c, null, 'EUR', 'annex');
        -- paid with the money of the next customer
        perform pg_temp.credit(c + 1, 'Q', '2026-10-04 10:00+02', 5000);
        perform pg_temp.apply(c, 'E', c + 1, 'Q', '2026-10-04 10:00+02', 900 + c, 'exact');
      else
        -- a cancelled rental whose charge no invoice took: its credit was never owed; and a credit of the house
        perform pg_temp.credit(c, 'R', '2026-10-06 10:00+02', 1200, 'adjustment');
        perform pg_temp.credit(c, 'G', '2026-10-07 10:00+02', 350, 'adjustment');
        insert into public.reservation_charges (workspace_id, reservation_id, member_id, rental_id, rental_revision, unit, units, unit_fee_cents, amount_cents, vat_percent, period, description,
                                                ledger_charge_id, ledger_reversal_id, reversed_at)
        values (pg_temp.id('ws'), gen_random_uuid(), pg_temp.id('customer' || c), gen_random_uuid(), 1, 'hour', 1, 1200, 1200, 0, '2026-10', 'R', pg_temp.id('D' || c), pg_temp.id('R' || c),
                '2026-10-06 10:00+02');
    end case;
  end loop;
  -- the history of the matches is dated as what it tells, not as this file runs
  update public.invoice_match_history h
     set at = case when h.subject = 'event' then case h.image ->> 'status' when 'confirmed' then '2026-11-03 10:00+01'::timestamptz else '2026-10-25 10:00+01' end
                   when h.op = 'delete' then (h.image ->> 'matched_at')::timestamptz + interval '10 days'
                   when h.op = 'update' then coalesce((h.image ->> 'writeoff_at')::timestamptz, '2026-11-03 10:00+01')
                   else (h.image ->> 'matched_at')::timestamptz end
   where h.workspace_id = pg_temp.id('ws') and h.subject <> 'history';
  -- the stamp dates a new row now, whatever it was given
  alter table public.ledger_credit_moves enable trigger zz_system_columns_stamp;
  alter table public.bank_line_payment_reversals enable trigger zz_system_columns_stamp;
  update public.ledger_credit_moves set created_datetime = moved_at where workspace_id = pg_temp.id('ws');
  update public.bank_line_payment_reversals set created_datetime = '2026-11-02 10:00+01' where workspace_id = pg_temp.id('ws');
  set local session_replication_role = origin;
end;
$seed$;
do $s$ begin perform pg_temp.seed(); perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.id('user'), 'role', 'authenticated')::text, true); end $s$;

create temp table moments (at timestamptz);
insert into moments select x::timestamptz from unnest(array['2026-09-16 00:00+02', '2026-10-01 00:00+02', '2026-10-02 12:00+02', '2026-10-05 12:00+02', '2026-10-08 12:00+02',
  '2026-10-11 00:00+02', '2026-10-15 10:00+02', '2026-10-19 00:00+02', '2026-10-21 00:00+02', '2026-10-26 00:00+01', '2026-11-01 00:00+01', '2026-12-01 00:00+01']) x;
create temp table customers as select m.id from public.members m where m.workspace_id = pg_temp.id('ws') and m.status = 'customer';

-- What is asked before and after: every statement and its history at every moment, and the check of nine periods on both sites.
create function pg_temp.answers() returns table (what text, answer text) language sql as $f$
  select 'item', concat_ws(' ', c.id, t.at, x) from customers c cross join moments t cross join lateral public.customer_statement_items(pg_temp.id('ws'), c.id, t.at) x
  union all
  select 'part', concat_ws(' ', c.id, t.at, x) from customers c cross join moments t cross join lateral public.invoice_member_match_payments_at(pg_temp.id('ws'), c.id, t.at) x
  union all
  select 'match', concat_ws(' ', c.id, t.at, x) from customers c cross join moments t cross join lateral public.invoice_member_matches_at(pg_temp.id('ws'), c.id, t.at) x
  union all
  select 'statement', concat_ws(' ', c.id, public.customer_statement_v1(pg_temp.id('ws'), c.id, '2026-10-31'),
                                public.customer_statement_period_v1(pg_temp.id('ws'), c.id, '2026-10-01', '2026-11-30')) from customers c
  union all
  select 'check', concat_ws(' ', s.n, p.a, p.b, public.period_check_v1(pg_temp.id('ws'), pg_temp.id(s.n), p.a, p.b))
    from (values ('site'), ('annex')) s(n)
   cross join (values (date '2026-09-01', date '2026-09-30'), ('2026-10-01', '2026-10-31'), ('2026-11-01', '2026-11-30'), ('2026-09-01', '2026-12-31'),
                      ('2026-10-02', '2026-10-09'), ('2026-10-10', '2026-10-10'), ('2026-10-20', '2026-10-20'), ('2026-10-05', '2026-10-25'), ('2026-11-03', '2026-11-03')) p(a, b)
$f$;
create temp table answers as select * from pg_temp.answers();

-- ── the fixture holds what it says ──
select is((select string_agg(distinct coalesce(x.line ->> 'state', x.line ->> 'category'), ' ' order by coalesce(x.line ->> 'state', x.line ->> 'category'))
             from customers c cross join moments t cross join lateral public.customer_statement_items(pg_temp.id('ws'), c.id, t.at) x),
  'adjustment awaiting_approval credit_note open partly_paid payment', 'the statements hold every kind of line');
select is((select concat_ws(' ', count(*) filter (where (x.line ->> 'credited')::boolean), count(distinct x.currency), count(*) filter (where x.line -> 'allocations' <> '[]'))
             from customers c cross join lateral public.customer_statement_items(pg_temp.id('ws'), c.id, '2026-11-01 00:00+01') x),
  '4 2 20', 'four invoices whose rest a credit note covers, two currencies, and what was paid on each');
select is((select string_agg(m.key, ' ' order by m.key)
             from jsonb_array_elements(public.period_check_v1(pg_temp.id('ws'), pg_temp.id('site'), '2026-09-01', '2026-12-31') #> '{receivables,currencies}') c
            cross join lateral (select * from jsonb_each_text(c -> 'movements') union all select * from jsonb_each_text(c #> '{unspent,movements}')) m
            where m.value <> '0' and c ->> 'currency' = 'EUR'),
  'applied credited credited deducted invoiced moved paid received refunded reversed voided written_off',
  'and the check of the four months names each movement; grouping two invoices moves nothing');
select is((select count(*) from answers a where a.what = 'check' and a.answer like '%"state": "unavailable"%'), 0::bigint, 'every section of every check was read');

-- ── many customers in one go ──
select is((select count(*) from (
    (select c.id, t.at, x::text from moments t cross join customers c cross join lateral public.customer_statement_items(pg_temp.id('ws'), c.id, t.at) x
     except all
     select x.member_id, t.at, (x.currency, x.kind, x.item_id, x.amount_cents, x.sort_at, x.sort_key, x.line)::text
       from moments t cross join lateral public.customer_statement_items_of(pg_temp.id('ws'), array(select id from customers), t.at) x)
    union all
    (select x.member_id, t.at, (x.currency, x.kind, x.item_id, x.amount_cents, x.sort_at, x.sort_key, x.line)::text
       from moments t cross join lateral public.customer_statement_items_of(pg_temp.id('ws'), array(select id from customers), t.at) x
     except all
     select c.id, t.at, x::text from moments t cross join customers c cross join lateral public.customer_statement_items(pg_temp.id('ws'), c.id, t.at) x)) d),
  0::bigint, 'the statements of all customers in one go are those of each one, row for row, at twelve moments');
select is((select count(*) from public.customer_statement_items_of(pg_temp.id('ws'), '{}', '2026-11-01')), 0::bigint, 'nobody asked for, nothing answered');
select is((select count(*) from public.customer_statement_items_of(gen_random_uuid(), array(select id from customers), '2026-11-01')), 0::bigint,
  'and nothing where the customers are not of the business named');
select ok(not has_function_privilege('authenticated', 'public.customer_statement_items_of(uuid, uuid[], timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.customer_statement_items_of(uuid, uuid[], timestamptz)', 'execute'),
  'no signed-in person reads it past customer_statement_v1, which asks who they are');

-- ── as it was before 1409 ──
CREATE OR REPLACE FUNCTION public.invoice_member_match_payments_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_match_payments
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query select (jsonb_populate_record(null::public.invoice_match_payments, h.image)).*
    from (select distinct on (s.subject_id) s.*
            from (select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = p_member_id))
                  union all
                  select x.* from public.invoice_match_history x
                   where x.workspace_id = p_workspace_id and x.subject = 'part' and x.at < p_cutoff
                     and x.subject_id = any (array(select h2.subject_id from public.invoice_match_history h2
                                                    where h2.workspace_id = p_workspace_id and h2.subject = 'part'
                                                      and (h2.image ->> 'payment_ledger_id')::uuid = any (array(
                                                        select le.id from public.ledger_entries le
                                                         where le.workspace_id = p_workspace_id and le.member_id = p_member_id
                                                           and le.kind = 'credit'))))) s
           order by s.subject_id, s.at desc, s.seq desc) h
   where h.op <> 'delete';
end
$function$;
CREATE OR REPLACE FUNCTION public.invoice_member_matches_at(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS SETOF invoice_matches
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return query select (jsonb_populate_record(null::public.invoice_matches, h.image)).*
    from (select distinct on (x.invoice_id) x.*
            from (select distinct on (s.subject_id) s.*
                    from public.invoice_match_history s
                   where s.workspace_id = p_workspace_id and s.subject = 'match' and s.at < p_cutoff
                     and s.invoice_id = any (array(select i.id from public.invoices i
                                                    where i.workspace_id = p_workspace_id and i.member_id = p_member_id))
                   order by s.subject_id, s.at desc, s.seq desc) x
           where x.op <> 'delete'
           order by x.invoice_id, x.at desc, x.seq desc) h;
end
$function$;
CREATE OR REPLACE FUNCTION public.customer_statement_items(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS TABLE(currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamp with time zone, sort_key text, line jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    with docs as (
      select i.id, i.number, i.currency, i.issued_at, i.total_cents, i.credit_of_invoice_id,
             (select mt.due_on from public.invoice_maturities mt where mt.invoice_id = i.id) as due_on,
             (i.voided_at is not null and i.voided_at < p_cutoff)
             or exists (select 1 from public.invoices s
                         where s.id = i.settled_by_invoice_id and s.issued_at < p_cutoff) as closed
        from public.invoices i
       where i.workspace_id = p_workspace_id and i.member_id = p_member_id
         and i.issued_at < p_cutoff and i.total_cents <> 0
    ),
    -- The parts allocated by the cutoff, what of each was kept as a credit on the account by then, and whether it
    -- awaits approval.
    parts as (
      select p.invoice_id, p.payment_ledger_id, p.amount_cents, p.matched_at,
             coalesce((select le.amount_cents from public.ledger_entries le
                        where le.id = p.credit_ledger_id and le.kind = 'credit' and le.category = 'adjustment'
                          and le.created_at < p_cutoff), 0) as kept_cents,
             coalesce(public.invoice_match_event_status_at(p.event_id, p_cutoff) = 'pending', false) as waiting
        from public.invoice_member_match_payments_at(p_workspace_id, p_member_id, p_cutoff) p
    ),
    due as (
      select d.*,
             -- a credit note is no credit for what its written-off invoice used up of it
             case when d.total_cents < 0 and not d.closed then public.credit_note_used_up_cents(d.id, p_cutoff) else 0 end
             + case
               when d.closed then 0
               when m.id is null then d.total_cents
               when m.status = 'pending' then d.total_cents
               when m.writeoff_at < p_cutoff then 0
               -- a credit note keeps what was not paid back on it
               when d.total_cents < 0 then least(d.total_cents + case when m.resolution = 'refunded' then abs(m.paid_cents)
                                                                      else abs(d.total_cents) end, 0)
               -- an invoice keeps what its payments did not cover, also once it is settled: its credit note, a line of
               -- its own below zero, covers that. The match says what is paid where the parts do not (an old record).
               else greatest(d.total_cents
                             - greatest(coalesce((select sum(pt.amount_cents) from parts pt
                                                   where pt.invoice_id = d.id and not pt.waiting), 0), m.paid_cents)
                             + coalesce((select sum(pt.kept_cents) from parts pt
                                          where pt.invoice_id = d.id and not pt.waiting), 0), 0)
             end as still_due,
             case
               when d.total_cents < 0 then 'credit_note'
               when m.id is not null and m.status = 'pending'
                 then 'awaiting_approval'
               when m.id is not null then 'partly_paid'
               else 'open'
             end as state
        from docs d
        left join public.invoice_member_matches_at(p_workspace_id, p_member_id, p_cutoff) m on m.invoice_id = d.id
    ),
    -- An invoice whose rest its own credit notes cover: nothing of it is to be collected.
    lines as (
      select x.*,
             x.still_due > 0
             and x.still_due <= coalesce((select -sum(c.still_due) from due c
                                           where c.credit_of_invoice_id = x.id and c.currency = x.currency
                                             and c.still_due < 0), 0) as credited
        from due x
    ),
    credits as (
      select le.id, le.category, le.description, le.occurred_on, le.created_at,
             le.amount_cents - coalesce((select sum(pt.amount_cents) from parts pt
                                          where pt.payment_ledger_id = le.id), 0) as left_cents
        from public.ledger_entries le
       where le.workspace_id = p_workspace_id and le.member_id = p_member_id
         and le.kind = 'credit' and le.category in ('payment', 'adjustment')
         and le.created_at < p_cutoff
         -- the credit of a cancelled rental whose charge no invoice took: the customer never owed it
         and not exists (select 1 from public.reservation_charges rc
                          where rc.ledger_reversal_id = le.id
                            and public.reservation_charge_month_invoice(rc, p_cutoff) is null)
         and not exists (select 1 from public.ledger_credit_moves cm
                          where (cm.from_credit_id = le.id or cm.reversal_ledger_id = le.id)
                            and cm.created_datetime < p_cutoff)
         and not exists (select 1 from public.counter_payment_reversals pr
                          where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)
         and not exists (select 1 from public.bank_line_payment_reversals br
                          where br.payment_ledger_id = le.id and br.created_datetime < p_cutoff)
         and not exists (select 1 from public.invoices i
                          where le.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = p_member_id
                            and i.period = le.period and i.issued_at > le.created_at
                            and i.issued_at < p_cutoff
                            and (i.voided_at is null or i.voided_at >= p_cutoff))
    )
  select d.currency, 'invoice', d.id, d.still_due::bigint, d.issued_at, d.number,
         jsonb_build_object(
           'invoice_id', d.id, 'number', d.number, 'issued_at', d.issued_at,
           'due_on', d.due_on, 'total_cents', d.total_cents,
           'still_due_cents', d.still_due, 'state', d.state, 'credited', d.credited,
           'allocations', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'payment_id', pt.payment_ledger_id, 'on', pt.matched_at,
                      'amount_cents', pt.amount_cents, 'awaiting_approval', pt.waiting)
                      order by pt.matched_at, pt.payment_ledger_id)
               from parts pt where pt.invoice_id = d.id), '[]'::jsonb))
    from lines d where d.still_due <> 0
  union all
  select w.currency_code, 'credit', c.id, -c.left_cents::bigint, c.created_at, c.id::text,
         jsonb_build_object(
           'ledger_id', c.id, 'category', c.category, 'description', c.description,
           'on', coalesce(c.occurred_on, c.created_at::date), 'left_cents', c.left_cents)
    from credits c, public.workspaces w
   where w.id = p_workspace_id and c.left_cents > 0;
$function$;
CREATE OR REPLACE FUNCTION public.period_check_receivables(p_workspace_id uuid, p_issuer_site_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unassigned boolean := public.period_check_takes_unassigned(p_workspace_id, p_issuer_site_id);
begin
  return (with customers as (
    select i.member_id from public.invoices i where i.workspace_id = p_workspace_id and i.issued_at < p_b
    union
    select le.member_id from public.ledger_entries le where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.created_at < p_b
  ), rows as (
    select c.member_id, x.currency, x.kind, x.item_id, 'opening' as what, case x.kind when 'credit' then -x.amount_cents else x.amount_cents end as cents
      from customers c cross join lateral public.customer_statement_items(p_workspace_id, c.member_id, p_a) x
    union all
    select c.member_id, x.currency, x.kind, x.item_id, 'closing', case x.kind when 'credit' then -x.amount_cents else x.amount_cents end
      from customers c cross join lateral public.customer_statement_items(p_workspace_id, c.member_id, p_b) x
    union all
    select m.member_id, m.currency, m.kind, m.item_id, m.what, m.amount_cents from public.period_check_moves(p_workspace_id, p_a, p_b) m
  ), r as materialized (
    select member_id, currency, kind, item_id, what, sum(cents)::bigint as cents from rows group by 1, 2, 3, 4, 5
  ), names (kind, what) as (
    values ('invoice', 'invoiced'), ('invoice', 'credited'), ('invoice', 'voided'), ('invoice', 'grouped'), ('invoice', 'paid'), ('invoice', 'overpaid'),
           ('invoice', 'refunded'), ('invoice', 'reopened'), ('invoice', 'written_off'),
           ('credit', 'received'), ('credit', 'credited'), ('credit', 'applied'), ('credit', 'freed'), ('credit', 'moved'), ('credit', 'reversed'), ('credit', 'deducted'),
           -- a name that came later, with the expenses paid back: none is in this file, it stands here so that the answers compare
           ('credit', 'refunded')
  ), sums as (
    select c.currency, k.kind,
           coalesce(sum(r.cents) filter (where r.what = 'opening'), 0) as opening, coalesce(sum(r.cents) filter (where r.what = 'closing'), 0) as closing,
           (select jsonb_object_agg(n.what, coalesce((select sum(y.cents) from r y where y.currency = c.currency and y.kind = k.kind and y.what = n.what), 0))
              from names n where n.kind = k.kind) as moves
      from (select distinct r.currency from r) c cross join (values ('invoice'), ('credit')) k(kind)
      left join r on r.currency = c.currency and r.kind = k.kind
     group by 1, 2
  ), items as (
    select r.member_id, r.currency, r.kind, r.item_id,
           coalesce(sum(r.cents) filter (where r.what = 'opening'), 0) as opening, coalesce(sum(r.cents) filter (where r.what = 'closing'), 0) as closing,
           coalesce(sum(r.cents) filter (where r.what not in ('opening', 'closing')), 0) as moved
      from r group by 1, 2, 3, 4
  ), differences as (
    select x.*, i.number, i.issued_at, le.description, le.created_at
      from items x left join public.invoices i on x.kind = 'invoice' and i.id = x.item_id
      left join public.ledger_entries le on x.kind = 'credit' and le.id = x.item_id
     where x.opening + x.moved <> x.closing
  ), elsewhere as (
    -- what the other sites of the business have billed: part of the customers' accounts, not of this issuer's books
    select x.currency, count(*) as documents, sum(x.opening) as opening, sum(x.moved) as moved, sum(x.closing) as closing
      from items x join public.invoices i on i.id = x.item_id
     where x.kind = 'invoice' and not (i.site_id is not distinct from p_issuer_site_id or (i.site_id is null and v_unassigned)) group by 1
  )
  select jsonb_build_object(
    'state', case when exists (select 1 from differences) then 'differences' else 'clean' end,
    'reconstructed_before', p_a < public.invoice_match_history_from(p_workspace_id),
    'currencies', coalesce((select jsonb_agg(jsonb_build_object('currency', s.currency, 'opening_cents', s.opening, 'movements', s.moves, 'closing_cents', s.closing,
        'unspent', (select jsonb_build_object('opening_cents', u.opening, 'movements', u.moves, 'closing_cents', u.closing)
                      from sums u where u.currency = s.currency and u.kind = 'credit')) order by s.currency)
      from sums s where s.kind = 'invoice'), '[]'::jsonb),
    'differences', coalesce((select jsonb_agg(jsonb_build_object('reason', 'does_not_add_up', 'customer_id', d.member_id, 'kind', d.kind, 'document_id', d.item_id,
        'number', coalesce(d.number, ''), 'reference', coalesce(d.description, ''), 'currency', d.currency, 'opening_cents', d.opening, 'moved_cents', d.moved,
        'closing_cents', d.closing, 'difference_cents', d.closing - d.opening - d.moved)
        order by d.currency, d.kind desc, coalesce(d.issued_at, d.created_at), d.item_id) from differences d), '[]'::jsonb),
    'known', coalesce((select jsonb_agg(jsonb_build_object('reason', 'other_site', 'currency', e.currency, 'documents', e.documents, 'opening_cents', e.opening,
        'moved_cents', e.moved, 'closing_cents', e.closing) order by e.currency) from elsewhere e), '[]'::jsonb)));
end
$function$;

create temp table before as select * from pg_temp.answers();
select cmp_ok((select count(*) from before where what = 'item'), '>', 1000::bigint, 'the comparison has something to compare');
select is((select count(*) from ((select * from before where what in ('part', 'match') except all select * from answers) union all
                                (select * from answers where what in ('part', 'match') except all select * from before)) d), 0::bigint, 'the parts and the matches of each customer at each moment are the same rows');
select is((select count(*) from ((select * from before where what = 'item' except all select * from answers) union all
                                (select * from answers where what = 'item' except all select * from before)) d), 0::bigint, 'so are the lines of each statement');
select is((select count(*) from ((select * from before where what = 'statement' except all select * from answers) union all
                                (select * from answers where what = 'statement' except all select * from before)) d), 0::bigint, 'so is what a person opens, at a day and for a period');
select is((select count(*) from ((select * from before where what = 'check' except all select * from answers) union all
                                (select * from answers where what = 'check' except all select * from before)) d), 0::bigint, 'and so is the check of nine periods on both sites, its digest included');
select * from finish();
rollback;