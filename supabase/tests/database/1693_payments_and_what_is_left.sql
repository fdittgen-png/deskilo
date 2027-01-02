-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A payment at the till and a credit that is kept say what they are as facts beside their stored sentence, and the next
-- invoice that takes the credit carries the facts on. The activity of an account says of each issued invoice what is left
-- of it and whether it is paid: whole, a part paid, paid, credited whole, a payment that waits; of a cancelled invoice, a
-- credit note, a payment it says nothing. Who is not signed in is refused. Rolled back.
begin;
select plan(22);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad((16930000 + n)::text, 12, '0'))::uuid
$f$;
-- What p_sql answers to p_user, or the code of the refusal.
create or replace function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(nullif(v, ''), 'done');
end
$f$;
-- The biller matches payment p_payment with invoice p_invoice.
create or replace function pg_temp.match(p_invoice int, p_payment int, p_resolution text, p_note text) returns text language sql as $f$
  select pg_temp.run_as(2, format('select public.match_invoice(%L, %L, %L, %L)::text', pg_temp.u(p_invoice), pg_temp.u(p_payment), p_resolution, p_note))
$f$;
-- What the payer's own app reads about document p_number: what is left / whether it is paid.
create or replace function pg_temp.left_of(p_number text) returns text language sql as $f$
  select coalesce(e ->> 'still_due_cents', 'null') || '/' || coalesce(e ->> 'paid_in_full', 'null')
    from jsonb_array_elements(pg_temp.run_as(3, 'select public.my_financial_activity_v2(''invoices'')::text')::jsonb) e
   where e ->> 'reference' = p_number
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'what-is-left-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'What is left', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(1), 'vat_registered',
   '{"moneyTab": true, "services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices", "viewFinances"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"');

insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, voided_at, credit_of_invoice_id)
select pg_temp.u(300 + n), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'L-' || n, 'Course', '[]', cents, 'EUR', 'Payer', 'What is left',
       'Owner', 'sig', case when void then now() end, case when credits is not null then pg_temp.u(300 + credits) end
  from (values (1, 10000, false, null::int), (2, 5000, false, null), (3, 5000, false, null), (4, 12000, false, null), (5, 3000, false, null),
               (6, 4000, true, null), (8, 2000, false, null), (10, 2500, false, null)) d(n, cents, void, credits);
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, credit_of_invoice_id)
values (pg_temp.u(307), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'L-7', 'Credit', '[]', -2000, 'EUR', 'Payer', 'What is left', 'Owner', 'sig', pg_temp.u(304)),
       (pg_temp.u(309), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'L-9', 'Credit', '[]', -2000, 'EUR', 'Payer', 'What is left', 'Owner', 'sig', pg_temp.u(308));
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
select pg_temp.u(400 + n), pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', cents, 'Transfer ' || n,
       to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM'), 'legacy'
  from (values (2, 6000), (3, 5500), (4, 3000), (10, 2500)) p(n, cents);

-- ---- a payment at the till ----
select set_config('t.till', pg_temp.run_as(1, format('select public.counter_till_save_v1(%L, %L, null, %L, null, true) ->> ''till_id''',
  pg_temp.u(101), pg_temp.u(901), 'Till 1')), false);
select set_config('t.s', pg_temp.run_as(1, format('select public.counter_session_open_v1(%L, %L, %L, 10000, null::jsonb) ->> ''session_id''',
  pg_temp.u(101), pg_temp.u(902), current_setting('t.till'))), false);
select set_config('t.paid', pg_temp.run_as(1, format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, 4000, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(903), current_setting('t.s'), pg_temp.u(301), '[{"kind": "cash", "amount_minor": 4000}]')), false);
select is(current_setting('t.paid')::jsonb ->> 'due_after_minor', '6000', '40.00 paid at the till of an invoice of 100.00');
select is((select l.text_facts from public.ledger_entries l where l.member_id = pg_temp.u(203) and l.description like 'Till payment %'),
  (select jsonb_build_object('kind', 'till_payment', 'version', 1, 'values',
            jsonb_build_object('number', split_part(l.description, ' ', 3), 'invoice', 'L-1'))
     from public.ledger_entries l where l.member_id = pg_temp.u(203) and l.description like 'Till payment %'),
  'it says its receipt and its invoice as facts');
select matches((select l.description from public.ledger_entries l where l.member_id = pg_temp.u(203) and l.text_facts ->> 'kind' = 'till_payment'),
  '^Till payment \S+ of invoice L-1$', 'and its stored sentence is the one of before');

-- ---- a credit that is kept ----
select is(pg_temp.match(302, 402, 'over_credit_note', 'rounding'), 'done', '60.00 is matched with an invoice of 50.00, the rest kept as a credit');
select is(pg_temp.match(303, 403, 'over_credit_note', ''), 'done', 'another 55.00 with one of 50.00, without a note');
select results_eq($t$select l.amount_cents, l.description, l.text_facts from public.ledger_entries l
                      where l.member_id = pg_temp.u(203) and l.category = 'adjustment' order by l.amount_cents desc$t$,
  $t$values (1000, 'Credit note L-2 — rounding'::text, '{"kind": "credit_kept", "version": 1, "values": {"number": "L-2", "note": "rounding"}}'::jsonb),
            (500, 'Credit note L-3', '{"kind": "credit_kept", "version": 1, "values": {"number": "L-3"}}')$t$,
  'each credit names its invoice, and its note where there is one');
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
select is((select count(*)::int from jsonb_array_elements(
             public.invoice_lines_for(pg_temp.u(203), to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM'))) e
            where e -> 'text' ->> 'kind' = 'credit_kept'), 2, 'the next invoice carries the facts of both on its lines');
select set_config('request.jwt.claims', '', true);

-- ---- the activity ----
select is(pg_temp.match(304, 404, 'under_accepted', 'a part'), 'done', '30.00 is paid on 120.00 of which 20.00 was credited');
select is(pg_temp.left_of('L-1'), '6000/false', 'a part paid at the till leaves 60.00');
select is(pg_temp.left_of('L-2'), '0/true', 'an invoice paid with more than its amount is paid');
select is(pg_temp.left_of('L-4'), '7000/false', '120.00, credited 20.00 and paid 30.00, leaves 70.00');
select is(pg_temp.left_of('L-5'), '3000/false', 'an invoice nobody paid is left whole');
select is(pg_temp.left_of('L-6'), 'null/null', 'a cancelled invoice says nothing');
select is(pg_temp.left_of('L-7'), 'null/null', 'nor does a credit note');
select is(pg_temp.left_of('L-8'), '0/false', 'an invoice credited whole has nothing left and is not called paid');
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
select is(pg_temp.match(310, 410, 'exact', ''), 'done', 'a payment of 25.00 is matched and waits for its approval');
select is((select status from public.invoice_matches where invoice_id = pg_temp.u(310)), 'pending', 'it waits');
select is(pg_temp.left_of('L-10'), '2500/false', 'a payment that waits has paid nothing yet');
select is((select count(*)::int from jsonb_array_elements(pg_temp.run_as(3, 'select public.my_financial_activity_v2(''payments'')::text')::jsonb) e
            where e ? 'still_due_cents' and e ->> 'still_due_cents' is null and e ->> 'paid_in_full' is null), 5, 'a payment answers null for both');

-- ---- who may ask ----
select is(pg_temp.run_as(2, 'select jsonb_array_length(public.my_financial_activity_v2(''invoices''))::text'), '0', 'another member sees none of it');
select throws_ok($t$select public.my_financial_activity_v2('invoices')$t$, 'P0001', 'not authenticated', 'who is not signed in is refused');
select is(has_function_privilege('anon', 'public.my_financial_activity_v2(text, timestamptz, uuid)', 'execute')
       or has_function_privilege('anon', 'public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb)', 'execute')
       or has_function_privilege('authenticated', 'public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)', 'execute'),
  false, 'the three functions stay closed to whom they were closed');

select * from finish();
rollback;
