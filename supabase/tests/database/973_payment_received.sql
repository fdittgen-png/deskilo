-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A payment is recorded on its invoice in one step. Four invoices, 405.00 together, are paid in cash today: each is paid
-- by one payment of the ledger. A part leaves the rest open, what is above the amount due stays the customer's credit,
-- the same request books nothing twice, and a business with a rule for payments gets a payment that waits. So does a
-- payment on one's own invoice where a second person can decide it. Rolled back.
begin;
select plan(48);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- What p_sql answers to user p_user, or the code and the detail of the refusal.
create or replace function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create or replace function pg_temp.today() returns date language sql as $f$ select public.workspace_today(pg_temp.u(101)) $f$;
-- User p_user records a payment of invoice p_n with request p_req: the answer without its ids, or the refusal.
create or replace function pg_temp.take(p_req int, p_n int, p_cents int, p_method text default 'cash', p_on date default null,
                                        p_note text default null, p_user int default 1, p_ws int default 101)
returns text language plpgsql as $f$
declare v text := pg_temp.run_as(p_user, format('select public.take_invoice_payment_v1(%L, %L, %L, %L, %L, %L, %L)::text',
  pg_temp.u(p_ws), pg_temp.u(p_n), p_cents, p_method, coalesce(p_on, pg_temp.today()), p_note, pg_temp.u(p_req)));
begin
  if v is null or v like 'ERR%' then return v; end if;
  perform set_config('t.last', v, false);
  return concat_ws(' ', v::jsonb ->> 'state', v::jsonb ->> 'matched_cents', v::jsonb ->> 'due_after_cents', v::jsonb ->> 'excess_cents',
                   case when v::jsonb ->> 'payment_id' is null then 'unbooked' end, case when (v::jsonb ->> 'replayed')::boolean then 'again' end);
end
$f$;
create or replace function pg_temp.last(k text) returns text language sql as $f$ select current_setting('t.last')::jsonb ->> k $f$;
create or replace function pg_temp.inv(p_n int, p_cents int, p_ws int default 101, p_member int default 202) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, source, service_date, due_on, issued_at)
  select pg_temp.u(p_n), w.id, pg_temp.u(p_member), pg_temp.u(case p_ws when 102 then 205 else 201 end), 'P-' || p_n, 'Course', '[]'::jsonb, p_cents, 'EUR', 'Payer', w.name,
         'Owner', 'sig', 'full', 'standalone', public.workspace_today(w.id), public.workspace_today(w.id), now()
    from public.workspaces w where w.id = pg_temp.u(p_ws)
$f$;
-- The payments booked for customer p_member: how many, and their sum.
create or replace function pg_temp.booked(p_member int default 202) returns text language sql as $f$
  select count(*) || ' ' || coalesce(sum(le.amount_cents), 0) from public.ledger_entries le
   where le.member_id = pg_temp.u(p_member) and le.kind = 'credit' and le.category = 'payment'
$f$;

do $seed$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'received-' || n || '@deskilo.test', '', now(), now(), now()
    from unnest(array[1, 2, 3, 4]) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
  select pg_temp.u(n), 'Received ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', '{"moneyTab": true, "invoicing": true, "customRoles": true}'::jsonb
    from unnest(array[101, 102]) n;
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
         (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
         (pg_temp.u(204), pg_temp.u(101), pg_temp.u(3), true, true, 'active', '2026-01-01');
  insert into public.members (id, workspace_id, managed_name, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(203), pg_temp.u(102), 'Elsewhere', false, false, 'active', '2026-01-01');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(205), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');
  -- 206 may issue invoices and is neither owner nor admin
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(206), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
  insert into public.workspace_roles (id, workspace_id, key, permissions)
  values (pg_temp.u(601), pg_temp.u(101), 'biller', array['issueInvoices', 'viewFinances']);
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(601), pg_temp.u(206));
  perform pg_temp.inv(321, 10000, 101, 206), pg_temp.inv(322, 10000, 101, 206), pg_temp.inv(323, 10000, 102, 205),
          pg_temp.inv(324, 10000, 101, 201), pg_temp.inv(325, 10000, 101, 201);
  perform pg_temp.inv(301, 10000), pg_temp.inv(302, 12500), pg_temp.inv(303, 8000), pg_temp.inv(304, 10000);
  perform pg_temp.inv(305, 10000), pg_temp.inv(306, 10000), pg_temp.inv(307, 10000), pg_temp.inv(308, 10000), pg_temp.inv(309, 10000);
  update public.invoices set voided_at = now() where id = pg_temp.u(309);
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, kind, source, service_date, due_on, issued_at)
  values (pg_temp.u(311), pg_temp.u(102), pg_temp.u(203), pg_temp.u(205), 'E-1', 'Course', '[]'::jsonb, 10000, 'EUR', 'Elsewhere', 'Received 102',
          'Owner', 'sig', 'full', 'standalone', public.workspace_today(pg_temp.u(102)),
          public.workspace_today(pg_temp.u(102)), now());
end
$seed$;

-- ── 405.00 in four invoices, cash, today ──
select is(pg_temp.take(401, 301, 10000), 'booked 10000 0 0', 'the first invoice is paid');
select is(pg_temp.take(402, 302, 12500), 'booked 12500 0 0', 'the second');
select is(pg_temp.take(403, 303, 8000), 'booked 8000 0 0', 'the third');
select is(pg_temp.take(404, 304, 10000), 'booked 10000 0 0', 'the fourth');
select is(pg_temp.booked(), '4 40500', 'one payment of the ledger for each: 405.00');
select is((select count(*) || ' ' || sum(m.paid_cents) || ' ' || string_agg(distinct m.resolution || ' ' || m.status, ', ') from public.invoice_matches m
            where m.workspace_id = pg_temp.u(101)), '4 40500 exact confirmed', 'and each invoice is matched as paid');
select is((select le.occurred_on || ' ' || le.allocation_mode || ' ' || (e.payload ->> 'method') || ' ' || e.status
             from public.ledger_entries le join public.events e on e.id = le.event_id where le.id = pg_temp.last('payment_id')::uuid),
          pg_temp.today() || ' explicit cash confirmed', 'the payment has its day and its way, and no month takes it');

-- ── a part, then the rest and more ──
select is(pg_temp.take(405, 305, 4000, 'card', pg_temp.today() - 1), 'booked 4000 6000 0', 'a part leaves 60.00 due');
select is((select le.occurred_on from public.ledger_entries le where le.id = pg_temp.last('payment_id')::uuid), pg_temp.today() - 1, 'booked on its own day');
select is(public.invoice_still_due_cents(pg_temp.u(305)), 6000::bigint, 'and the invoice stays open for them');
select is(pg_temp.take(406, 305, 7500, 'cheque'), 'booked 6000 0 1500', '75.00 by cheque pay the rest, 15.00 are above it');
select is(public.payment_left_cents(pg_temp.last('payment_id')::uuid)::bigint, 1500::bigint, 'which stay the customer''s credit');

-- ── the same request ──
select set_config('t.first', pg_temp.last('payment_id'), false);
select is(pg_temp.take(406, 305, 7500, 'cheque'), 'booked 6000 0 1500 again', 'the same request has the same answer');
select is(pg_temp.last('payment_id'), current_setting('t.first'), 'and names the same payment');
select is(pg_temp.booked(), '6 52000', 'nothing is booked twice');
select is(pg_temp.take(406, 306, 7500, 'cheque'), 'ERR DKG30 {"reason": "request_changed"}', 'the same request for another invoice is refused');

-- ── what is refused ──
select is(pg_temp.take(411, 311, 100), 'ERR DKB02', 'an invoice of another business');
select is(pg_temp.take(412, 399, 100), 'ERR DKB02', 'an invoice that was not issued');
select is(pg_temp.take(413, 309, 100), 'ERR DKI03', 'a cancelled invoice');
select is(pg_temp.take(414, 301, 100), 'ERR DKI06', 'an invoice that is paid');
select is(pg_temp.take(415, 306, 0), 'ERR DKC07 {"reason": "not_positive"}', 'no amount');
select is(pg_temp.take(416, 306, -100), 'ERR DKC07 {"reason": "not_positive"}', 'an amount below zero');
select is(pg_temp.take(417, 306, 100, 'cash', pg_temp.today() + 1), 'ERR DKC17 {"reason": "paid_on_future"}', 'a day in the future');
select is(pg_temp.take(418, 306, 100, 'barter'), 'ERR DKC17 {"reason": "method_unknown"}', 'a way the business does not have');
select matches(pg_temp.take(419, 306, 100, 'cash', null, null, 2), '^ERR', 'a customer records nothing on an invoice');
insert into public.book_periods (workspace_id, period_from, period_to, reason)
values (pg_temp.u(101), pg_temp.today() - 60, pg_temp.today() - 30, 'owner');
select matches(pg_temp.take(420, 306, 100, 'cash', pg_temp.today() - 40), '^ERR DKB08', 'a day inside a closed period of the books');
select is(pg_temp.booked(), '6 52000', 'and nothing of it is booked');

-- ── one's own invoice: a second person decides, where there is one ──
select is(pg_temp.take(441, 321, 10000, p_user => 4), 'waiting 10000 0 0 unbooked', 'who may issue invoices pays their own exactly: it waits');
select set_config('t.own', pg_temp.last('waiting_event_id'), false);
select is(pg_temp.take(442, 322, 13000, p_user => 4), 'waiting 10000 0 3000 unbooked', 'and with an excess: it waits too');
select is(pg_temp.booked(206), '0 0', 'nothing is booked and nothing credited');
select is(public.invoice_still_due_cents(pg_temp.u(321)) || ' ' || public.invoice_still_due_cents(pg_temp.u(322)), '10000 10000', 'both invoices are still due');
select is(pg_temp.run_as(4, format('select public.respond_to_event(%L, true)::text', pg_temp.last('waiting_event_id'))), 'ERR DKN01',
          'the person cannot approve it themselves');
select is(pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', current_setting('t.own'))), '', 'another person approves the first');
select is((select m.status || ' ' || m.paid_cents from public.invoice_matches m where m.invoice_id = pg_temp.u(321)) || ', ' || pg_temp.booked(206),
          'confirmed 10000, 1 10000', 'the invoice is paid with one payment of the ledger');
select is(pg_temp.take(443, 323, 10000, p_user => 3, p_ws => 102), 'booked 10000 0 0', 'an owner alone in the business pays their own in one step');
select is(pg_temp.booked(205), '1 10000', 'booked once');
select is(pg_temp.take(444, 324, 10000), 'waiting 10000 0 0 unbooked', 'an owner beside another owner waits for them');

-- ── a rule for the payments of invoices: the match waits ──
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
select is(pg_temp.take(431, 306, 12000), 'waiting 10000 0 2000', 'the payment is booked and its match waits for a second person');
select is(public.invoice_match_blocker(pg_temp.u(306)), 'matched', 'meanwhile the invoice takes no other payment');
select is(pg_temp.run_as(3, format('select public.respond_to_event(%L, true)::text', pg_temp.last('waiting_event_id'))), '', 'a second person approves it');
select is((select m.status || ' ' || m.paid_cents from public.invoice_matches m where m.invoice_id = pg_temp.u(306)), 'confirmed 10000', 'and the invoice is paid');

-- ── a rule for payments: the payment itself waits ──
update public.validation_policies set event_type = 'payment' where workspace_id = pg_temp.u(101);
select is(pg_temp.take(432, 307, 12000), 'waiting 10000 0 2000 unbooked', 'nothing is booked before it is approved');
select is(pg_temp.take(433, 307, 5000), 'ERR DKC06', 'and the invoice is not put in a second payment');
select is((select string_agg(coalesce(pg_temp.run_as(x, format('select public.respond_to_event(%L, true)::text', pg_temp.last('waiting_event_id'))), 'done'), ', ')
             from unnest(array[3, 2]) x), ', ', 'a second person and the customer approve it');
select is((select m.status || ' ' || m.paid_cents from public.invoice_matches m where m.invoice_id = pg_temp.u(307)) || ', ' || pg_temp.booked(),
          'confirmed 10000, 8 76000', 'then it is booked once, pays the invoice, and 20.00 stay as credit');

-- ── the rule lets the owner validate their own ──
select is(pg_temp.take(445, 325, 10000), 'waiting 10000 0 0 unbooked', 'the switch off: the owner''s own payment waits');
update public.events set status = 'expired', decided_at = now() where id = pg_temp.last('waiting_event_id')::uuid;
update public.validation_policies set owner_may_self_validate = true where workspace_id = pg_temp.u(101);
select is(pg_temp.take(446, 325, 10000), 'booked 10000 0 0', 'the switch on: it is booked in one step');
select is(pg_temp.take(447, 308, 10000), 'waiting 10000 0 0 unbooked', 'a payment of somebody else''s invoice still waits');

select * from finish();
rollback;
