-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A payment that left an invoice open. What its claim left out is listed for whoever may match payments, a declared one
-- and one made online alike, with the reason as a word and never with a text of the database. The list asks the invoice
-- how it stands: a row goes with the match, with another payment and with a cancelled invoice, and nobody clears it.
-- Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as
  $$ select ('00000000-0000-4000-8000-000016930' || lpad(n::text, 3, '0'))::uuid $$;
-- Runs one statement as the person [p_user] of the app: its answer, or its refusal with the code and the words.
create or replace function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'refused ' || sqlstate || ': ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'none');
end
$f$;
-- What [p_user] reads: each row as number, way and reason, in the order of the numbers.
create or replace function pg_temp.listed(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format($q$select string_agg((r ->> 'number') || ' ' || (r ->> 'way') || ' ' || (r ->> 'reason'), ', '
    order by r ->> 'number') from jsonb_array_elements(public.payments_left_open_v1(%L)) r$q$, pg_temp.u(101)))
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'left-open-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Left open', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"moneyTab": true, "invoicing": true, "onlinePayments": true, "customRoles": true}'),
       (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"moneyTab": true, "invoicing": true}');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
       (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '2026-01-01');
-- 2 matches payments, 4 only reads the finances, 3 is the customer, 5 owns another business
insert into public.workspace_roles (id, workspace_id, key, permissions)
values (pg_temp.u(251), pg_temp.u(101), 'biller', array['issueInvoices']), (pg_temp.u(252), pg_temp.u(101), 'reader', array['viewFinances']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
values (pg_temp.u(101), pg_temp.u(251), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(252), pg_temp.u(204));
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, period, issued_at, kind, voided_at)
select pg_temp.u(300 + n), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'O-' || n, 'Invoice ' || n, '[]', cents, currency, 'Payer',
       'Left open', 'Owner', 'sig', '2026-' || lpad(n::text, 2, '0'), '2026-01-01'::timestamptz + n * interval '1 day', 'full', null
  from (values (1, 5000, 'EUR'), (2, 3000, 'EUR'), (3, 2000, 'CHF'), (4, 4000, 'EUR'), (5, 1500, 'EUR'), (6, 900, 'EUR'), (7, 800, 'EUR')) i(n, cents, currency);

-- ---- a payment online of two invoices that pays only the first ----
insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency, status, claimed_invoice_ids)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(203), 'stripe', 'left-open-1', '2026-01', 5000, 'EUR', 'created', array[pg_temp.u(301), pg_temp.u(302)]);
select lives_ok($$select public.settle_online_payment('stripe', 'left-open-1', 'cap-1', 5000)$$, 'the payment online arrives');
select is(pg_temp.listed(1), 'O-2 online payment_used', 'the invoice it did not reach is listed, the one it paid is not');

-- ---- a declared payment in euros of an invoice in francs, and one of an invoice that is cancelled ----
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, status, payload)
select pg_temp.u(500 + n), pg_temp.u(101), 'payment', 'submitted', pg_temp.u(203), pg_temp.u(203), 'pending',
       jsonb_build_object('amount_cents', cents, 'note', '', 'method', 'transfer', 'paid_on', '2026-04-02', 'period', '2026-04', 'currency', 'EUR',
                          'claim', jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(300 + n), 'number', 'O-' || n)))
  from (values (3, 2000), (4, 4000), (7, 800)) c(n, cents);
select is(pg_temp.listed(1), 'O-2 online payment_used', 'a payment that waits for its approval has left nothing open yet');
select is(pg_temp.run_as(1, format('select ''done'' from (select public.respond_to_event(%L, true)) x', pg_temp.u(503))), 'done', 'the owner approves the payment in euros');
select is(pg_temp.listed(1), 'O-2 online payment_used, O-3 declared other_currency', 'the invoice in francs stays open, and the list says why');
update public.invoices set voided_at = now() where id = pg_temp.u(304);
select is(pg_temp.run_as(1, format('select ''done'' from (select public.respond_to_event(%L, true)) x', pg_temp.u(504))), 'done', 'a payment of a cancelled invoice is approved');
select is((select payload -> 'claim_outcome' -> 'left_out' -> 0 ->> 'reason' from public.events where id = pg_temp.u(504)), 'voided', 'its outcome says that the invoice cannot be matched');
select is(pg_temp.listed(1), 'O-2 online payment_used, O-3 declared other_currency', 'a cancelled invoice waits for nothing, so no row is made');
select is(pg_temp.run_as(1, format('select ''done'' from (select public.respond_to_event(%L, true)) x', pg_temp.u(507))), 'done', 'a payment that pays its invoice is approved');

-- ---- what was stored before ----
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, status, payload)
select pg_temp.u(500 + n), pg_temp.u(101), 'payment', 'submitted', pg_temp.u(203), pg_temp.u(203), 'confirmed',
       jsonb_build_object('amount_cents', 1500, 'note', '', 'paid_on', '2026-05-02', 'period', '2026-05', 'currency', 'EUR') || outcome
  from (values (5, jsonb_build_object('claim_outcome', jsonb_build_object('applied', '[]'::jsonb, 'left_out', jsonb_build_array(
                 jsonb_build_object('invoice_id', pg_temp.u(305), 'number', 'O-5', 'reason', 'error', 'code', 'P0001', 'words', 'a text of the database'))))),
               (6, jsonb_build_object('claim_outcome', jsonb_build_object('applied', '[]'::jsonb)))) s(n, outcome);
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, event_id, occurred_on)
select pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', 1500, 'Earlier ' || n, '2026-05', pg_temp.u(500 + n), '2026-05-02'
  from generate_series(5, 6) n;
select is(pg_temp.listed(1), 'O-2 online payment_used, O-3 declared other_currency, O-5 declared error',
  'an outcome stored earlier is listed, one that left nothing out is not');
select is(pg_temp.run_as(1, format($q$select r::text from jsonb_array_elements(public.payments_left_open_v1(%L)) r where r ->> 'number' = 'O-5'$q$, pg_temp.u(101)))::jsonb,
  jsonb_build_object('invoice_id', pg_temp.u(305), 'number', 'O-5', 'customer', 'Payer', 'payment_id', pg_temp.u(605), 'payer_member_id', pg_temp.u(203),
                     'way', 'declared', 'reason', 'error', 'amount_cents', 1500, 'left_cents', 1500, 'currency', 'EUR', 'paid_on', '2026-05-02'),
  'the row leads to its invoice and its payment, and carries no text of the database');

-- ---- who may read it ----
select is(pg_temp.listed(2), pg_temp.listed(1), 'who may match payments reads the same');
select is(pg_temp.listed(4), 'refused 42501: you may not match payments', 'who only reads the finances does not');
select is(pg_temp.listed(3), 'refused 42501: you may not match payments', 'nor does the customer');
select is(pg_temp.listed(5), 'refused 42501: you may not match payments', 'nor does the owner of another business');
select ok(not has_function_privilege('anon', 'public.payments_left_open_v1(uuid)', 'execute'), 'nor does anybody who is not signed in');

-- ---- a row goes with its invoice ----
select pg_temp.run_as(1, format('select ''done'' from (select public.match_invoice(%L, %L, ''exact'', '''')) x', pg_temp.u(305), pg_temp.u(605)));
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period)
values (pg_temp.u(612), pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', 3000, 'Another payment', '2026-05');
select pg_temp.run_as(1, format('select ''done'' from (select public.match_invoice(%L, %L, ''exact'', '''')) x', pg_temp.u(302), pg_temp.u(612)));
update public.invoices set voided_at = now() where id = pg_temp.u(303);
select is(pg_temp.listed(1), 'none', 'matched, paid another way or cancelled: nothing is listed any more');

select * from finish();
rollback;
