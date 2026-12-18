-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4456 (E05): a board's sale whose answer was lost is sent again with the same request, and the database holds one sale.
-- The board's two commands (counter_board_receipt_draft_v1 and counter_board_receipt_finalize_v1, 1001) are called
-- twice with the same request id, as the board does after a dropped reply or a restart; the second answer is the first
-- one, marked as a replay, and the database is read back: one receipt, one number, one tender of the sale total. The
-- same request id with another payment, or a new request id for the finalized receipt, adds nothing. A cashier whose
-- sale right was removed, or a business that turned its till boards off, sells nothing more through the board. A request
-- id answers only the person who sent it: another cashier sending the same id is refused (DKG31) and learns nothing of
-- the sale; the same id with another payment is refused with its own code (DKG30). Rolled back.
begin;
select plan(19);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.till(p_req int, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_name))
$f$;
create or replace function pg_temp.sopen(p_req int, p_till uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 0, null::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till))
$f$;
create or replace function pg_temp.bdraft(p_till uuid, p_req int, p_receipt uuid, p_rev int, p_price text, p_user int default 1) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_receipt_draft_v1(%L, %L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), p_receipt, p_rev,
    format('[{"description": "Item", "quantity": "1", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]', p_price)))
$f$;
create or replace function pg_temp.bfin(p_till uuid, p_req int, p_receipt uuid, p_rev int, p_cents bigint, p_user int default 1) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_board_receipt_finalize_v1(%L, %L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_till, pg_temp.u(p_req), p_receipt, p_rev,
    format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
$f$;
create or replace function pg_temp.tenders() returns bigint language sql as $f$
  select count(*) from public.counter_tenders where receipt_id = current_setting('t.r')::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'breplay-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

do $d$
begin
  perform set_config('t.a', pg_temp.f(pg_temp.till(90001, 'Till A'), 'till_id'), false);
  perform pg_temp.sopen(90002, current_setting('t.a')::uuid);
  -- the board's draft: its answer reaches the board
  perform set_config('t.d1', pg_temp.bdraft(current_setting('t.a')::uuid, 90010, null, null, '5.00'), false);
  perform set_config('t.r', pg_temp.f(current_setting('t.d1'), 'receipt_id'), false);
  -- the same draft once more, as after a lost answer
  perform set_config('t.d2', pg_temp.bdraft(current_setting('t.a')::uuid, 90010, null, null, '5.00'), false);
  -- the payment: its answer is lost on the way, and the board sends the same request again
  perform set_config('t.f1', pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 500), false);
  perform set_config('t.f2', pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 500), false);
end
$d$;

select is(pg_temp.f(current_setting('t.d2'), 'receipt_id'), current_setting('t.r'), 'a draft sent again is the same receipt');
select is(pg_temp.f(current_setting('t.d2'), 'replayed'), 'true', 'answered as a replay');
select is((select count(*) from public.counter_receipts r join public.counter_till_sessions s on s.id = r.till_session_id
            where s.till_id = current_setting('t.a')::uuid), 1::bigint, 'the till holds one receipt, not two');
select ok(pg_temp.f(current_setting('t.f1'), 'number') is not null, 'the payment finalizes the sale with a number');
select is(pg_temp.f(current_setting('t.f2'), 'number'), pg_temp.f(current_setting('t.f1'), 'number'),
  'the same payment sent again answers the same number');
select is(pg_temp.f(current_setting('t.f2'), 'replayed'), 'true', 'as a replay, not a second sale');
-- read back from the database
select is(pg_temp.tenders(), 1::bigint, 'the database holds one tender for the sale');
select is((select sum(amount_minor) from public.counter_tenders where receipt_id = current_setting('t.r')::uuid), 500::numeric,
  'of the sale total');
select is((select count(*) from public.counter_receipts where workspace_id = pg_temp.u(101) and state = 'finalized' and number is not null),
  1::bigint, 'and one finalized, numbered receipt');
-- the same request with another payment, and a new request for the finalized receipt
select is(pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 600), 'ERR DKG30 {"reason": "request_changed"}',
  'the same request id with another payment is refused with its own code');
select is(left(pg_temp.bfin(current_setting('t.a')::uuid, 90021, current_setting('t.r')::uuid, 1, 500), 9), 'ERR DKL04',
  'a new request to pay the finalized receipt is refused');
-- another cashier of the business sends the same request ids
select is(pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 500, 2), 'ERR DKG31 {"reason": "request_owner"}',
  'the payment''s request id sent by another cashier is refused');
select is(pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 600, 2), 'ERR DKG31 {"reason": "request_owner"}',
  'with other values too: another cashier learns nothing of the request');
select is(pg_temp.bdraft(current_setting('t.a')::uuid, 90010, null, null, '5.00', 2), 'ERR DKG31 {"reason": "request_owner"}',
  'and gets no stored draft either');
select is(pg_temp.f(pg_temp.bfin(current_setting('t.a')::uuid, 90020, current_setting('t.r')::uuid, 1, 500), 'number'), pg_temp.f(current_setting('t.f1'), 'number'),
  'the cashier who sent it is still answered');
select is(pg_temp.tenders(), 1::bigint, 'none of these adds a tender');
select is((select number from public.counter_receipts where id = current_setting('t.r')::uuid), pg_temp.f(current_setting('t.f1'), 'number'),
  'and the receipt keeps its number');
-- what the database checks again on every command of the board: the cashier's right and the business's switch
update public.workspaces set role_permissions = '{"member": [], "admin": ["issueInvoices"]}' where id = pg_temp.u(101);
select is(left(pg_temp.bdraft(current_setting('t.a')::uuid, 90030, null, null, '5.00', 2), 9), 'ERR DKN01',
  'a cashier whose sale right was removed sells nothing on the board');
update public.workspaces set feature_flags = feature_flags || '{"counterEmbeddedTerminal": false}' where id = pg_temp.u(101);
select is(left(pg_temp.bdraft(current_setting('t.a')::uuid, 90031, null, null, '5.00'), 9), 'ERR DKN01',
  'nor does anyone once the business turned its till boards off');

select * from finish();
rollback;
