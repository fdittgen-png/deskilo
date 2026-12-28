-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A second person at the till (1372): a refund and a cash difference below, at and above the limit; whose approval counts, for
-- what and how long; two corrections of one sale count together; the only holder of the right decides alone and the log
-- says so; wrong PINs of every kind of approval lock together; the refusal of a close names no figure; off changes nothing.
begin;
select plan(62);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_till uuid, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, %L, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_name))
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.entry(p_user int, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text, p_doc uuid default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason, p_doc))
$f$;
create or replace function pg_temp.draft(p_user int, p_req int, p_till uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    (p_body::jsonb || jsonb_build_object('till_id', p_till))::text))
$f$;
create or replace function pg_temp.fin(p_user int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;

-- a sale of four pieces at 10.00, paid in cash; a correction of p_qty of them; and all that is given back in another way
create or replace function pg_temp.sale4(p_req int, p_till uuid, p_ref text) returns uuid language sql as $f$
  select pg_temp.f(pg_temp.fin(1, p_req + 1, pg_temp.f(pg_temp.draft(1, p_req, p_till, format('{"source_ref": "%s", "lines": [{"description": "Item", "quantity": "4", "unit_price": "10.00", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}', p_ref)), 'receipt_id')::uuid, 1, '[{"kind": "cash", "amount_minor": 4000}]'), 'receipt_id')::uuid
$f$;
create or replace function pg_temp.corr2(p_req int, p_receipt uuid) returns uuid language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt,
    format('{"reason": "x", "lines": [{"corrects_line_id": "%s", "quantity": "2"}]}', (select id from public.counter_receipt_lines where receipt_id = p_receipt and line_no = 1)))), 'receipt_id')::uuid
$f$;
-- without an approval the call is the one of the last release, which knows four names
create or replace function pg_temp.back(p_user int, p_req int, p_corr uuid, p_amount bigint, p_approval text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(p_workspace_id => %L, p_request_id => %L, p_correction_id => %L, p_refunds => %L::jsonb%s)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_corr, format('[{"kind": "other", "amount_minor": %s}]', p_amount),
    case when p_approval is null then '' else format(', p_approval_id => %L', p_approval) end))
$f$;
create or replace function pg_temp.shut(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text, p_approval text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(p_workspace_id => %L, p_request_id => %L, p_session_id => %L, p_counted_minor => %s, p_denominations => null, p_difference_reason => %L, p_banked_minor => 0%s)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_reason, case when p_approval is null then '' else format(', p_approval_id => %L', p_approval) end))
$f$;
create or replace function pg_temp.ask(p_user int, p_req int, p_action text, p_subject uuid, p_amount bigint, p_approver int, p_pin text default '482615') returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_second_person_approve_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_action, p_subject, p_amount, pg_temp.u(p_approver), p_pin))
$f$;
-- a payment of the invoice p_invoice in cash, and that payment taken back
create or replace function pg_temp.pay(p_req int, p_invoice int, p_amount bigint) returns uuid language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting('t.s0'), pg_temp.u(p_invoice), p_amount, format('[{"kind": "cash", "amount_minor": %s}]', p_amount))), 'receipt_id')::uuid
$f$;
create or replace function pg_temp.unpay(p_req int, p_receipt uuid, p_approval text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_reverse_v1(p_workspace_id => %L, p_request_id => %L, p_till_session_id => %L, p_receipt_id => %L%s)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting('t.s0'), p_receipt, case when p_approval is null then '' else format(', p_approval_id => %L', p_approval) end))
$f$;
create or replace function pg_temp.setting(p_key text, p_value jsonb) returns void language sql as $f$
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), p_key, p_value)
  on conflict do nothing;
  update public.setting_values set value = p_value where workspace_id = pg_temp.u(101) and key = p_key;
$f$;
create or replace function pg_temp.v(p_name text) returns uuid language sql as $f$ select current_setting('t.' || p_name)::uuid $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- 1 the owner and 3 an admin hold both rights; 2 and 5 work the till without them; 4 is an admin who is away
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'second-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, live_since, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Second ES', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(1), 'prod', now(), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments", "approveCounterDiscounts"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'paused'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active');
insert into public.account_badge_pins (user_id, pin_hash) select pg_temp.u(n), extensions.crypt('482615', extensions.gen_salt('bf', 4)) from generate_series(1, 5) n;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
select pg_temp.setting('counter.fiscal_obligation', '"none"');
select set_config('t.till', pg_temp.f(pg_temp.till(1, 7001, null, 'Till 1'), 'till_id'), false);
select set_config('t.s0', pg_temp.f(pg_temp.sopen(1, 7002, pg_temp.v('till'), 1000), 'session_id'), false);
select set_config('t.r1', pg_temp.sale4(7010, pg_temp.v('till'), 'a')::text, false), set_config('t.r2', pg_temp.sale4(7012, pg_temp.v('till'), 'b')::text, false);
select set_config('t.c1', pg_temp.corr2(7014, pg_temp.v('r1'))::text, false), set_config('t.c2', pg_temp.corr2(7015, pg_temp.v('r1'))::text, false), set_config('t.c3', pg_temp.corr2(7016, pg_temp.v('r2'))::text, false);

-- ── the refund ───────────────────────────────────────────────────────────────
select is(pg_temp.back(1, 7101, pg_temp.v('c1'), 100), format('{"replayed": false, "left_minor": "1900", "correction_id": "%s", "refunded_minor": "100"}', pg_temp.v('c1')), 'off, as delivered: a refund answers as before');
select pg_temp.setting('counter.refund_second_person', '"above"'), pg_temp.setting('counter.refund_second_person_limit_minor', '2000');
select is(pg_temp.back(1, 7102, pg_temp.v('c1'), 1899), format('{"replayed": false, "left_minor": "1", "correction_id": "%s", "refunded_minor": "1999"}', pg_temp.v('c1')), 'below the limit: 19.99 of the sale go back without a second person');
select is(pg_temp.f(pg_temp.back(1, 7103, pg_temp.v('c1'), 1), 'refunded_minor'), '2000', 'exactly the limit is not above it');
select is(pg_temp.back(1, 7104, pg_temp.v('c2'), 1), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'one cent more, on another correction of the same sale, asks for a second person');
select is((select count(*) from public.counter_refunds where receipt_id = pg_temp.v('c2')) + (select count(*) from public.purchase_requests where request_id = pg_temp.u(7104)), 0::bigint, 'and nothing was written');
select is(pg_temp.f(pg_temp.back(1, 7105, pg_temp.v('c3'), 300), 'refunded_minor'), '300', 'another sale has its own count');

select is(pg_temp.ask(1, 7110, 'refund', pg_temp.v('c2'), 500, 201), '{"ok": false, "reason": "not_allowed"}', 'nobody approves their own refund while another could');
select is(pg_temp.ask(1, 7110, 'refund', pg_temp.v('c2'), 500, 202), '{"ok": false, "reason": "not_allowed"}', 'nor does a member without the right');
select is(pg_temp.ask(1, 7110, 'refund', pg_temp.v('c2'), 500, 204), '{"ok": false, "reason": "not_allowed"}', 'nor one who is away');
select is(pg_temp.ask(2, 7110, 'refund', pg_temp.v('c2'), 500, 203), 'ERR DKN01 ', 'who may not give money back asks for nothing');
select is(pg_temp.ask(1, 7110, 'gift', pg_temp.v('c2'), 500, 203), 'ERR DKL02 {"reason": "second_person_shape"}', 'an unknown action is refused');
select is(pg_temp.ask(1, 7110, 'refund', pg_temp.v('c2'), 500, 203, '111111'), '{"ok": false, "reason": "wrong_pin"}', 'a wrong PIN is told');
select is(pg_temp.run_as(pg_temp.u(1), format('select public.counter_second_person_approvers_v1(%L, ''refund'')::text', pg_temp.u(101)))::jsonb -> 0 ->> 'member_id', pg_temp.u(203)::text, 'the till offers the admin');
select is(jsonb_array_length(pg_temp.run_as(pg_temp.u(1), format('select public.counter_second_person_approvers_v1(%L, ''refund'')::text', pg_temp.u(101)))::jsonb), 1, 'and nobody else: not the one who asks, nor the one away');

select set_config('t.a1', pg_temp.f(pg_temp.ask(1, 7110, 'refund', pg_temp.v('c2'), 500, 203), 'approval_id'), false);
select is(pg_temp.back(1, 7110, pg_temp.v('c2'), 501, current_setting('t.a1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'the approval is not for another amount');
select is(pg_temp.back(1, 7111, pg_temp.v('c2'), 500, current_setting('t.a1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'nor for another request');
select is(pg_temp.back(3, 7110, pg_temp.v('c2'), 500, current_setting('t.a1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'nor for another person');
select pg_temp.setting('counter.refund_second_person', '"always"');
select is(pg_temp.back(1, 7110, pg_temp.v('c3'), 500, current_setting('t.a1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'always: a small refund asks too, and the approval is not for another correction');
select pg_temp.setting('counter.refund_second_person', '"above"');
update public.counter_second_person_approvals set decided_at = now() - interval '10 minutes' where id = pg_temp.v('a1');
select is(pg_temp.back(1, 7110, pg_temp.v('c2'), 500, current_setting('t.a1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'nor after ten minutes');
update public.counter_second_person_approvals set decided_at = now() - interval '9 minutes' where id = pg_temp.v('a1');
select is(pg_temp.back(1, 7110, pg_temp.v('c2'), 500, current_setting('t.a1'))::jsonb, jsonb_build_object('replayed', false, 'left_minor', '1500', 'correction_id', pg_temp.v('c2'), 'refunded_minor', '500', 'approved_by', public.account_display_name(pg_temp.u(3))), 'the same request goes through with it and names who approved');
select is((select approved_by_member_id::text || ' ' || decided_alone from public.counter_refunds where receipt_id = pg_temp.v('c2')), pg_temp.u(203) || ' false', 'the refund keeps who approved it');
select is(pg_temp.f(pg_temp.back(1, 7110, pg_temp.v('c2'), 500), 'replayed'), 'true', 'sent again, it answers as done');
select is(pg_temp.run_as(pg_temp.u(1), 'select id::text from public.counter_second_person_approvals limit 1'), 'ERR 42501 ', 'nobody reads the approvals directly');
select set_config('t.a2', pg_temp.f(pg_temp.ask(1, 7112, 'refund', pg_temp.v('c2'), 200, 203), 'approval_id'), false), set_config('t.a3', pg_temp.f(pg_temp.ask(1, 7113, 'refund', pg_temp.v('c2'), 100, 203), 'approval_id'), false);
select is(pg_temp.f(pg_temp.back(1, 7113, pg_temp.v('c2'), 100, current_setting('t.a3')), 'refunded_minor'), '600', 'a second approval, a second refund');
select is(pg_temp.back(1, 7112, pg_temp.v('c2'), 200, current_setting('t.a2')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'more was given back meanwhile: the approval no longer fits');
update public.counter_second_person_approvals set used_at = now(), measured_minor = 2800 where id = pg_temp.v('a2');
select is(pg_temp.back(1, 7112, pg_temp.v('c2'), 200, current_setting('t.a2')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'an approval that was used does not count again');
update public.counter_second_person_approvals set used_at = null where id = pg_temp.v('a2');
select is(pg_temp.f(pg_temp.back(1, 7112, pg_temp.v('c2'), 200, current_setting('t.a2')), 'refunded_minor'), '800', 'and unused it would have');

-- ── a payment of an invoice taken back ───────────────────────────────────────
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature)
select pg_temp.u(400 + n), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'F-' || n, 'Course', '[]', 1999 + n, 'EUR', 'C', 'Second ES', 'O', 'sig' from generate_series(1, 3) n;
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1) on conflict do nothing;
select set_config('t.p' || n, pg_temp.pay(7500 + n, 400 + n, 1999 + n)::text, false) from generate_series(1, 3) n;
-- the parts of one invoice go back from the latest to the first
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature)
values (pg_temp.u(404), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'F-4', 'Course', '[]', 3000, 'EUR', 'C', 'Second ES', 'O', 'sig');
select pg_temp.pay(7520, 404, 1500), pg_temp.pay(7522, 404, 1500);
select set_config('t.q' || x.n, x.id::text, false) from (
  select r.id, row_number() over (order by coalesce(p.booked_at, p.matched_at) desc, p.id desc) n from public.counter_receipts r
    join public.invoice_match_payments p on p.payment_ledger_id = (r.frozen #>> '{settles,ledger_id}')::uuid
   where p.invoice_id = pg_temp.u(404)) x;
select is(pg_temp.f(pg_temp.unpay(7524, pg_temp.v('q1')), 'reversed_minor'), '1500', 'one part of an invoice, under the limit, is taken back without a second person');
select is(pg_temp.unpay(7525, pg_temp.v('q2')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'the other part, under the limit alone and above it together, asks for one');
select is((select pg_temp.f(x, 'reversed_minor') || ' ' || pg_temp.f(x, 'approved_by') from pg_temp.unpay(7525, pg_temp.v('q2'), pg_temp.f(pg_temp.ask(1, 7525, 'refund', pg_temp.v('q2'), 1500, 203), 'approval_id')) x), '1500 ' || public.account_display_name(pg_temp.u(3)), 'and the approval fits what the reversal measures');
select is((select measured_minor from public.counter_second_person_approvals where request_id = pg_temp.u(7525)), 3000::bigint, 'which is both parts');
select is(pg_temp.f(pg_temp.unpay(7510, pg_temp.v('p1')), 'reversed_minor'), '2000', 'a payment of exactly the limit is taken back without a second person');
select set_config('t.receipts', (select count(*) from public.counter_receipts where workspace_id = pg_temp.u(101))::text, false);
select is(pg_temp.unpay(7511, pg_temp.v('p2')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'one cent more asks for a second person');
select is((select count(*) from public.counter_payment_reversals where payment_receipt_id = pg_temp.v('p2'))::text || ' ' || (select count(*) from public.counter_receipts where workspace_id = pg_temp.u(101)), '0 ' || current_setting('t.receipts'), 'and nothing was written');
select set_config('t.k1', pg_temp.f(pg_temp.ask(1, 7511, 'refund', pg_temp.v('c2'), 2001, 203), 'approval_id'), false), set_config('t.k2', pg_temp.f(pg_temp.ask(1, 7512, 'refund', pg_temp.v('p2'), 2001, 203), 'approval_id'), false);
select is(pg_temp.unpay(7511, pg_temp.v('p2'), current_setting('t.k1')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'an approval for a correction does not fit a payment');
select is(pg_temp.back(1, 7512, pg_temp.v('c2'), 10, current_setting('t.k2')), 'ERR DKL24 {"action": "refund", "reason": "second_person"}', 'nor one for a payment a correction');
select is((select pg_temp.f(x, 'reversed_minor') || ' ' || pg_temp.f(x, 'approved_by') from pg_temp.unpay(7511, pg_temp.v('p2'), pg_temp.f(pg_temp.ask(1, 7511, 'refund', pg_temp.v('p2'), 2001, 203), 'approval_id')) x), '2001 ' || public.account_display_name(pg_temp.u(3)), 'its own approval lets the same request through');
select is((select approved_by_member_id::text || ' ' || decided_alone from public.counter_payment_reversals where payment_receipt_id = pg_temp.v('p2')), pg_temp.u(203) || ' false', 'the reversal keeps who approved it');

-- ── the close ────────────────────────────────────────────────────────────────
create or replace function pg_temp.fresh(p_req int, p_name text) returns uuid language sql as $f$
  select pg_temp.f(pg_temp.sopen(2, p_req + 1, pg_temp.f(pg_temp.till(1, p_req, null, p_name), 'till_id')::uuid, 1000), 'session_id')::uuid
$f$;
select set_config('t.' || x.n, pg_temp.fresh(x.r, 'Till ' || x.n)::text, false) from (values ('d0', 7200), ('d1', 7203), ('d2', 7206), ('d3', 7209), ('d4', 7212), ('d5', 7215), ('d6', 7218)) x(n, r);
select is(pg_temp.shut(2, 7300, pg_temp.v('d0'), 1, 'other'), format('{"replayed": false, "session_id": "%s", "banked_minor": "0", "counted_minor": "1", "expected_minor": "1000", "difference_minor": "-999", "unresolved_card_minor": "0"}', pg_temp.v('d0')), 'off, as delivered: a close answers as before');
select pg_temp.setting('counter.difference_second_person', '"above"'), pg_temp.setting('counter.difference_second_person_limit_minor', '500');
select is(pg_temp.f(pg_temp.shut(2, 7301, pg_temp.v('d1'), 1499, 'other'), 'difference_minor'), '499', 'a difference below the limit closes');
select is(pg_temp.f(pg_temp.shut(2, 7302, pg_temp.v('d2'), 500, 'other'), 'difference_minor'), '-500', 'so does one of exactly the limit');
select is(pg_temp.shut(2, 7303, pg_temp.v('d3'), 499, null), 'ERR DKL13 {"reason": "difference_reason"}', 'the missing reason is asked for first');
select is(pg_temp.shut(2, 7303, pg_temp.v('d3'), 499, 'other'), 'ERR DKL24 {"action": "cash_difference", "reason": "second_person"}', 'one cent above asks for a second person and names no figure');
select is(pg_temp.shut(2, 7303, pg_temp.v('d3'), 1501, 'other'), 'ERR DKL24 {"action": "cash_difference", "reason": "second_person"}', 'nor on which side the difference lies');
select is((select state from public.counter_till_sessions where id = pg_temp.v('d3')), 'open', 'the till stays open');
select is(pg_temp.ask(2, 7303, 'cash_difference', pg_temp.v('d3'), 499, 205), '{"ok": false, "reason": "not_allowed"}', 'who may not see the finances approves no difference');
select is(pg_temp.ask(5, 7303, 'cash_difference', pg_temp.v('d3'), 499, 203), 'ERR DKN01 ', 'who may not close this till asks for nothing');
select set_config('t.b1', pg_temp.ask(2, 7303, 'cash_difference', pg_temp.v('d3'), 499, 203), false);
select is((select string_agg(k, ' ' order by k) from jsonb_object_keys(current_setting('t.b1')::jsonb) k), 'approval_id ok', 'the approval states no figure either');
select is(pg_temp.f(pg_temp.entry(1, 7304, pg_temp.v('d3'), 'paid_in', 100, 'change'), 'replayed'), 'false', 'cash is put in meanwhile');
select is(pg_temp.shut(2, 7303, pg_temp.v('d3'), 499, 'other', pg_temp.f(current_setting('t.b1'), 'approval_id')), 'ERR DKL24 {"action": "cash_difference", "reason": "second_person"}', 'the difference is another one: asked again');
select is(pg_temp.shut(2, 7303, pg_temp.v('d3'), 499, 'other', pg_temp.f(pg_temp.ask(2, 7303, 'cash_difference', pg_temp.v('d3'), 499, 203), 'approval_id'))::jsonb - array['session_id', 'replayed', 'banked_minor', 'unresolved_card_minor', 'counted_minor'],
  jsonb_build_object('expected_minor', '1100', 'difference_minor', '-601', 'approved_by', public.account_display_name(pg_temp.u(3))), 'approved again, the same request closes the till');
select pg_temp.setting('counter.difference_second_person', '"always"');
select is(pg_temp.f(pg_temp.shut(2, 7305, pg_temp.v('d4'), 1000, null), 'difference_minor'), '0', 'always: a till without a difference needs nobody');

-- ── one holder of the right ──────────────────────────────────────────────────
update public.members set status = 'paused' where id = pg_temp.u(203);
select is(pg_temp.shut(2, 7306, pg_temp.v('d5'), 990, 'other'), 'ERR DKL24 {"action": "cash_difference", "reason": "second_person"}', 'who may not see the finances never decides alone');
select is(pg_temp.f(pg_temp.shut(1, 7307, pg_temp.v('d6'), 990, 'other'), 'decided_alone'), 'true', 'the only one who may does');
select is(pg_temp.f(pg_temp.back(1, 7308, pg_temp.v('c2'), 50), 'decided_alone'), 'true', 'and gives money back alone');
select is(pg_temp.f(pg_temp.unpay(7513, pg_temp.v('p3')), 'decided_alone'), 'true', 'and takes a payment back alone');
select is((select jsonb_agg(payload - array['session_id', 'receipt_id'] order by payload ->> 'what', (payload ->> 'amount_cents')::int) from public.events where workspace_id = pg_temp.u(101) and type = 'sole_decision' and actor_member_id = pg_temp.u(201) and status = 'applied'),
  jsonb_build_array('{"what": "cash_difference", "currency": "EUR", "reference": "Till d6", "amount_cents": -10, "measured_cents": 10}'::jsonb,
    jsonb_build_object('what', 'till_refund', 'currency', 'EUR', 'reference', (select number from public.counter_receipts where id = pg_temp.v('c2')), 'amount_cents', 50, 'measured_cents', 2850, 'limit_cents', 2000),
    jsonb_build_object('what', 'till_refund', 'currency', 'EUR', 'reference', (select number from public.counter_receipts where id = pg_temp.v('p3')), 'amount_cents', 2002, 'measured_cents', 2002, 'limit_cents', 2000)),
  'each once in the log, with who, what, how much and the limit');
update public.members set status = 'active' where id = pg_temp.u(203);
-- a business goes live once; the fixture steps back without the guard of that
alter table public.workspaces disable trigger user;
update public.workspaces set environment = 'dev', live_since = null where id = pg_temp.u(101);
select set_config('t.alone', public.counter_second_person(pg_temp.u(101), pg_temp.u(201), 'refund', pg_temp.v('c2'), pg_temp.u(7309), 10, 2860, null)::text, false);
select is(current_setting('t.alone') || (select payload ->> 'test_side' from public.events where workspace_id = pg_temp.u(101) and type = 'sole_decision' and payload ->> 'measured_cents' = '2860'), '{"decided_alone": true}true', 'the owner who only practises takes the second decision too, and the log says it was practice');
update public.workspaces set environment = 'prod', live_since = now() where id = pg_temp.u(101);
alter table public.workspaces enable trigger user;

-- ── wrong PINs lock together ─────────────────────────────────────────────────
-- the owner approves now: two wrong PINs for a refund, one for a close, two for a discount make the five that lock
insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(301), pg_temp.u(101), 'Item', 1000);
insert into public.counter_discount_approvals (workspace_id, receipt_id, receipt_revision, item_id, discount_percent, quantity, approver_member_id, asked_by_member_id, outcome)
select pg_temp.u(101), pg_temp.v('r1'), 1, pg_temp.u(301), 15, 1, pg_temp.u(201), pg_temp.u(202), 'wrong_pin' from generate_series(1, 2);
select is((select string_agg(pg_temp.f(pg_temp.ask(3, 7400 + n, 'refund', pg_temp.v('c2'), 10, 201, '000000'), 'reason'), ' ') from generate_series(1, 2) n) || ' ' || pg_temp.f(pg_temp.ask(2, 7403, 'cash_difference', pg_temp.v('d5'), 10, 201, '000000'), 'reason'), 'wrong_pin wrong_pin wrong_pin', 'five wrong PINs are taken');
select is(pg_temp.ask(3, 7404, 'refund', pg_temp.v('c2'), 10, 201), '{"ok": false, "reason": "locked"}', 'then the right one waits');
select is(public.counter_approver_answer(pg_temp.u(101), pg_temp.u(201), 'approveCounterDiscounts', '482615'), 'locked', 'for a discount too');

-- ── who may call what ────────────────────────────────────────────────────────
select is((select string_agg(p.proname, ' ' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('counter_refund_v1', 'counter_invoice_payment_reverse_v1', 'counter_session_close_v1', 'counter_second_person', 'counter_second_person_told', 'counter_refund_second_person', 'counter_approver_answer', 'counter_sale_given_back', 'counter_invoice_given_back', 'counter_second_person_right', 'counter_second_person_approve_v1', 'counter_second_person_approvers_v1')
            and has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')),
  'counter_invoice_payment_reverse_v1 counter_refund_v1 counter_second_person_approve_v1 counter_second_person_approvers_v1 counter_session_close_v1', 'one function of each name is open to the signed-in till; the helpers to nobody');

select * from finish();
rollback;
