-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: every row is dated by the database's own clock; no assertion compares a day
--
-- An order whose invoice was taken into a collective invoice says what became of the collective one: unpaid, partly, paid, given up;
-- after the collective one is void it is as before. A payment for it is refused with the way to the collective invoice, nobody is
-- reminded of it, and its project keeps the sale. Orders of 100.00 each. Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00576100' || lpad(n::text, 4, '0'))::uuid;
$$;
-- one command as user n: its answer, or ERR with the state and the detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  execute 'reset role';
  return btrim('ERR ' || sqlstate || ' ' || coalesce(d, ''));
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'collective' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner; 2 an admin who issues invoices; 3 the customer; 4 another member, who reads no money
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Collective', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true,
          "invoiceCreditNotes": true, "reminderEmail": true, "moneyTab": true, "workspaceOverview": true,
          "dunning": true, "invoiceSettlement": true, "freelanceProjects": true, "paymentReminders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
-- 80.00 and a rate of 25 % make 100.00
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'A quarter', 25, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.today() returns date language sql stable security definer as $$ select public.workspace_today(pg_temp.u(101)) $$;
-- whether a payment and a payout wait for an approval from now on
create function pg_temp.approvals(p_on boolean) returns void language sql as $$
  delete from public.validation_policies where workspace_id = pg_temp.u(101) and event_type = 'invoice_payment';
  insert into public.validation_policies (workspace_id, event_type) select pg_temp.u(101), 'invoice_payment' where p_on;
$$;
-- an order of 100.00, confirmed and invoiced: the settings oc.o<k> and oc.i<k> name it and its invoice
-- a step of the fixture that was refused stops the file with its reason
create function pg_temp.must(p_answer text) returns text language plpgsql as $f$
begin
  if p_answer like 'ERR%' then raise exception 'the fixture was refused: %', p_answer; end if;
  return p_answer;
end $f$;
create function pg_temp.sale(k text) returns void language plpgsql as $f$
declare v_o text; v_prep jsonb;
begin
  v_o := pg_temp.must(pg_temp.as_user(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, %L, 'Work', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), 'PO-' || k, jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1', 'unit_price', '80', 'vat_rate_id', pg_temp.u(301),
      'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))))::jsonb ->> 'order_id';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o)));
  v_prep := pg_temp.must(pg_temp.as_user(1, format($s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 10)::text$s$, pg_temp.u(101), v_o)))::jsonb;
  perform pg_temp.must(pg_temp.as_user(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$, pg_temp.u(101), v_o,
    v_prep ->> 'draft_revision', gen_random_uuid())));
  perform set_config('oc.o' || k, v_o, false);
  perform set_config('oc.i' || k, (select invoice_id::text from public.customer_order_invoicings where order_id = v_o::uuid), false);
end $f$;
create function pg_temp.inv(k text) returns uuid language sql as $$ select current_setting('oc.i' || k)::uuid $$;
-- money of the customer came in, and p_cents of it are matched with the invoice: the answer of the request
create function pg_temp.pay(k text, p_cents int, p_resolution text default 'under_accepted', p_received int default null) returns text language plpgsql as $f$
declare v uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values (pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', coalesce(p_received, p_cents), 'Transfer', to_char(pg_temp.today(), 'YYYY-MM'), 'explicit') returning id into v;
  return pg_temp.as_user(2, format('select public.match_invoice(%L, %L, %L, %L, %s)::text', pg_temp.inv(k), v, p_resolution, 'a note', p_cents));
end $f$;
-- the invoice credited by p_quantity of its one line: oc.i<p_note> names the credit note
create function pg_temp.credit(k text, p_quantity text, p_note text) returns void language sql as $$
  select set_config('oc.i' || p_note, pg_temp.as_user(1, format($s$select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text$s$,
      pg_temp.u(101), i.id, gen_random_uuid(),
      (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l)))::jsonb ->> 'invoice_id', false)
    from public.invoices i where i.id = pg_temp.inv(k)
$$;
create function pg_temp.pay_back(k text, p_cents int) returns text language sql as $$
  select pg_temp.as_user(2, format('select public.settle_credit_invoice(%L, %L, %s, pg_temp.today(), %L)::text', pg_temp.inv(k), 'back', p_cents, 'transfer'))
$$;
create function pg_temp.give_up(k text) returns text language sql as $$
  select pg_temp.as_user(2, format('select case when public.request_invoice_writeoff(%L, %L) is not null then %L end', pg_temp.inv(k), 'gone', 'asked'))
$$;
-- the owner answers the request of kind p_type that waits for the invoice
create function pg_temp.answer(k text, p_type text, p_accept boolean) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.respond_to_event(%L, %L)::text', e.id, p_accept)) from public.events e
   where e.workspace_id = pg_temp.u(101) and e.type = p_type and e.status = 'pending' and e.payload ->> 'invoice_id' = pg_temp.inv(k)::text
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── what each place says of an invoice ───────────────────────────────────
-- the balance: total, paid, credited, given up, waiting, to collect | to pay back, payout waiting
create function pg_temp.balance(k text) returns text language plpgsql as $f$
declare v text;
begin
  execute format($s$select concat_ws(' ', total, paid, credited, given_up, waiting, to_collect, '|', to_pay_back, payout_waiting, currency)
                      from public.invoice_balance(%L)$s$, pg_temp.inv(k)) into v;
  return v;
exception when undefined_function then return 'no balance';
end $f$;
-- the order: state, paid, open, given up
create function pg_temp.ordered(k text) returns text language sql as $$
  select concat_ws(' ', p ->> 'state', p ->> 'paid_minor', p ->> 'open_minor', p ->> 'given_up_minor')
    from (select pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('oc.o' || k)))::jsonb -> 'payment' as p) x
$$;
-- the reminder, twenty days after the invoice was due: phase, hold, collectible, waiting, the level that is due
create function pg_temp.reminder(k text) returns text language sql as $$
  select concat_ws(' ', s ->> 'phase', coalesce(s ->> 'hold', 'free'), s ->> 'collectible_cents', s ->> 'pending_cents', coalesce(s ->> 'level_due', 'none'))
    from (select public.invoice_dunning_state_core(pg_temp.inv(k), now() + interval '30 days') as s) x
$$;


-- the invoices of the letters p_ks taken into one collective invoice, named by p_into
create function pg_temp.gather(p_into text, p_ks text[]) returns void language plpgsql as $f$
begin
  perform set_config('oc.i' || p_into, pg_temp.must(pg_temp.as_user(2, format('select public.settle_invoices(%L, %L, %L::uuid[])::text', pg_temp.u(101), pg_temp.u(203),
    (select array_agg(pg_temp.inv(k)) from unnest(p_ks) k)))), false);
end $f$;
-- one key of the order's payment
create function pg_temp.said(k text, p_path text[]) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('oc.o' || k)))::jsonb -> 'payment' #>> p_path
$$;
-- one document of the project, and one figure of its orders
create function pg_temp.document(k text) returns text language sql as $$
  select d ->> 'state' from jsonb_array_elements(public.project_documents(pg_temp.u(101), pg_temp.u(401)) -> 'documents') d where d ->> 'id' = pg_temp.inv(k)::text
$$;
create function pg_temp.project() returns text language sql as $$
  select concat_ws(' ', x #>> '{orders,invoiced}', x #>> '{orders,paid}', x ->> 'unpaid') from (select public.project_overview(pg_temp.u(101), pg_temp.u(401)) as x) y
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── 1: two orders in one collective invoice, paid in two parts ───────────
do $s$ begin
  perform pg_temp.sale('a'); perform pg_temp.sale('b');
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  insert into public.freelance_projects (id, workspace_id, customer, title, starts) values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(203), 'The work', '2026-01-05');
  set local session_replication_role = replica;
  update public.customer_orders set project_id = pg_temp.u(401), order_type = 'project' where id = current_setting('oc.oa')::uuid;
  set local session_replication_role = origin;
end $s$;
select is(pg_temp.ordered('a'), 'unpaid 0 10000 0', 'alone the order is unpaid');
select is(pg_temp.said('a', '{collective}'), null, '... and in no collective invoice');
select is(pg_temp.project(), '8000 0 10000', 'the project: 80.00 net invoiced, 100.00 to come');
do $s$ begin perform pg_temp.gather('s', array['a', 'b']); end $s$;
select is(pg_temp.ordered('a'), 'unpaid 0 10000 0', 'in the collective invoice it is unpaid, with its own amount');
select is(pg_temp.said('a', '{collective,invoice_id}'), pg_temp.inv('s')::text, '... and leads to the collective one');
select is(pg_temp.said('a', '{collective,number}'), (select number from public.invoices where id = pg_temp.inv('s')), '... by its number');
select is(pg_temp.said('a', '{invoice_id}'), pg_temp.inv('a')::text, '... its own invoice stays named');
select is(pg_temp.reminder('a'), 'settled free 0 0 none', 'nobody is reminded of the invoice that was taken');
select is(pg_temp.document('a'), 'unpaid', 'the project lists it as unpaid');
select is(pg_temp.project(), '8000 0 10000', '... and keeps the sale');
select is(pg_temp.as_user(1, format('select public.record_order_payment_v1(%L, %L, 1000, %L, pg_temp.today(), %L, %L)::text', pg_temp.u(101), current_setting('oc.oa'), 'transfer', '', gen_random_uuid())),
  'ERR DKQ03 ' || jsonb_build_object('reason', 'collected', 'divided', true, 'invoice_id', pg_temp.inv('s'), 'number', (select number from public.invoices where id = pg_temp.inv('s')))::text,
  'a payment for the order is refused with the way to the collective invoice');
select is(pg_temp.pay('a', 1000), 'ERR DKI04 ' || jsonb_build_object('reason', 'settled', 'divided', true, 'invoice_id', pg_temp.inv('s'), 'number', (select number from public.invoices where id = pg_temp.inv('s')))::text,
  'and so is one matched with its invoice');
select is(pg_temp.pay('s', 5000), 'ok', '50.00 of 200.00 are paid');
select is(pg_temp.ordered('a'), 'partly 0 10000 0', 'partly for the one');
select is(pg_temp.ordered('b'), 'partly 0 10000 0', '... and for the other');
select is(pg_temp.said('a', '{collective,divided}'), 'false', '... which nobody divided');
select is(pg_temp.document('a'), 'partly', '... in the project too');
select is(pg_temp.pay('s', 15000, 'exact'), 'ok', 'the rest is paid');
select is(pg_temp.ordered('a'), 'paid 10000 0 0', 'the order is paid');
select is(pg_temp.ordered('b'), 'paid 10000 0 0', '... and the other');
select is(pg_temp.said('a', '{collective,divided}'), 'true', '... with amounts that are known');
select is(pg_temp.document('a'), 'paid', 'the project says paid');
select is(pg_temp.project(), '8000 8000 0', '... in its figures too');

-- ── 2: the collective invoice is voided ──────────────────────────────────
do $s$ begin
  perform pg_temp.sale('c'); perform pg_temp.sale('d'); perform pg_temp.gather('t', array['c', 'd']);
end $s$;
select is(pg_temp.said('c', '{collective,invoice_id}'), pg_temp.inv('t')::text, 'in a collective invoice');
select is(pg_temp.as_user(1, format('select public.void_invoice(%L)::text', pg_temp.inv('t'))), 'ok', 'which is voided');
select is(pg_temp.ordered('c'), 'unpaid 0 10000 0', 'the order is as before');
select is(pg_temp.said('c', '{collective}'), null, '... in no collective invoice');
select is(pg_temp.pay('c', 10000, 'exact'), 'ok', '... and takes its own payment again');
select is(pg_temp.ordered('c'), 'paid 10000 0 0', '... which pays it');

-- ── 3: the rest of a collective invoice is given up ──────────────────────
do $s$ begin
  perform pg_temp.sale('e'); perform pg_temp.sale('f'); perform pg_temp.gather('v', array['e', 'f']);
  perform pg_temp.must(pg_temp.pay('v', 5000)); perform pg_temp.must(pg_temp.give_up('v'));
  perform pg_temp.must(pg_temp.answer('v', 'invoice_writeoff', true));
end $s$;
select is(pg_temp.ordered('e'), 'given_up 0 0 10000', 'given up, and never paid');
select is(pg_temp.said('e', '{collective,divided}'), 'false', '... with a part nobody divided');

-- ── 4: a deposit in a collective invoice ─────────────────────────────────
do $s$ begin
  perform pg_temp.sale('g'); perform pg_temp.sale('h'); perform pg_temp.sale('j');
  -- the invoice of g stands for the deposit of an order that has no invoice yet
  set local session_replication_role = replica;
  delete from public.customer_order_invoicings where order_id = current_setting('oc.oj')::uuid;
  update public.customer_orders set status = 'confirmed' where id = current_setting('oc.oj')::uuid;
  set local session_replication_role = origin;
  insert into public.customer_quote_deposits (workspace_id, order_id, invoice_id, amount_minor, currency, asked_by_member_id)
  values (pg_temp.u(101), current_setting('oc.oj')::uuid, pg_temp.inv('g'), 10000, 'EUR', pg_temp.u(201));
  perform pg_temp.gather('w', array['g', 'h']);
end $s$;
select is(pg_temp.said('j', '{deposits,0,due_minor}'), '10000', 'the deposit is still to be paid');
select is(pg_temp.said('j', '{deposits,0,collective,invoice_id}'), pg_temp.inv('w')::text, '... on the collective invoice');
select is(pg_temp.as_user(1, format('select public.record_order_payment_v1(%L, %L, 1000, %L, pg_temp.today(), %L, %L)::text', pg_temp.u(101), current_setting('oc.oj'), 'transfer', '', gen_random_uuid()))
    like 'ERR DKQ23 %' || (select number from public.invoices where id = pg_temp.inv('w')) || '%', true, 'its money is recorded there, and the refusal says so');
do $s$ begin perform pg_temp.must(pg_temp.pay('w', 20000, 'exact')); end $s$;
select is(pg_temp.said('j', '{deposits,0,due_minor}'), '0', 'paid with the collective invoice, the deposit is paid');

-- ── 5: who may read it, a chain and a circle ─────────────────────────────
do $s$ begin perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(4), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $s$;
select is(public.invoice_collective_json(pg_temp.inv('a')), '{"invoice_id": null, "number": null, "divided": true}'::jsonb, 'whoever may not open the collective invoice gets no number and no way');
do $s$ begin
  -- records of before: the collective invoice s was itself taken into t, which is void
  set local session_replication_role = replica;
  update public.invoices set settled_by_invoice_id = pg_temp.inv('v') where id = pg_temp.inv('t');
  update public.invoices set settled_by_invoice_id = pg_temp.inv('t') where id = pg_temp.inv('d');
end $s$;
select is((select state || ' ' || (collector_id = pg_temp.inv('v')) from public.invoice_standing(pg_temp.inv('d'))), 'given_up true', 'the way is followed to its end');
do $s$ begin set local session_replication_role = replica; update public.invoices set settled_by_invoice_id = pg_temp.inv('d') where id = pg_temp.inv('v'); end $s$;
select is((select count(*)::int from public.invoice_standing(pg_temp.inv('d'))), 1, 'a circle ends');
do $s$ begin set local session_replication_role = replica; update public.invoices set settled_by_invoice_id = null where id = pg_temp.inv('t'); end $s$;
select is((select state from public.invoice_standing(pg_temp.inv('d'))), 'void', 'a collective invoice that is void says void');
set local session_replication_role = origin;
select is(has_function_privilege('authenticated', 'public.invoice_standing(uuid)', 'execute')
       or has_function_privilege('authenticated', 'public.invoice_collective_json(uuid)', 'execute'), false, 'nobody asks for the reading itself');

select * from finish();
rollback;
