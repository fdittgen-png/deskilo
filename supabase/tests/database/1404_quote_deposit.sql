-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A deposit invoice from an accepted quote (1405), as the real roles. The deposit is a share or an amount of what was
-- accepted, with its VAT per rate, to the cent; the final invoice takes the paid deposit off by itself, line by line and
-- rate by rate, and names it. Covered: the three examples; a deposit credited in part; an amount instead of a share; a
-- quote invoiced through its order, also amended below the deposit; an unpaid, a void and a credited deposit; the same
-- request twice; another country, another business and a member without the right; the VAT return. Rolled back.
begin;
select plan(89);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005451' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- noon of a day in the month before, whatever the hour and the day this runs
create function pg_temp.last_month() returns timestamptz language sql as $$
  select (date_trunc('month', pg_temp.today()::timestamp) - interval '10 days' + interval '12 hours') at time zone 'Europe/Paris'
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'quotedeposit' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer in 101 (France), 3 a coworker there, 4 owner of 102 (Germany, where no deposit invoice is known)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Quote deposit', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "invoiceCreditNotes": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Angebot', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true}',
        'vat_registered', 'DE136695976', '30326504500014', 'Hauptstr. 1', 'Berlin', '10115', 'Hauptstr. 1, 10115 Berlin', '{}');
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01'),
       (pg_temp.u(303), pg_temp.u(102), 'Normal 19 %', 19, 'S', true, true, '2000-01-01')
on conflict do nothing;

-- one command as user n: its answer, or ERR with the state and the detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(d, '');
end $f$;
create function pg_temp.line(p_price text, p_rate int, p_id int) returns jsonb language sql as $$
  select jsonb_build_object('line_id', pg_temp.u(p_id), 'description', 'Work', 'quantity', '1',
    'unit_price', p_price, 'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'vat_rate_id', pg_temp.u(p_rate),
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'))
$$;
-- an accepted quote of business ws with these lines
create function pg_temp.quote(n int, ws int, p_lines jsonb) returns text language plpgsql as $f$
declare v_customer text; v_q text;
begin
  v_customer := pg_temp.as_user(n, format(
    $s$select public.billing_customer_create_v1(%L, %L::jsonb, 'business')::text$s$, pg_temp.u(ws),
    '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'));
  v_q := pg_temp.as_user(n, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, 'BUYER-1', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(ws), v_customer, p_lines::text))::jsonb ->> 'quote_id';
  perform pg_temp.as_user(n, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(ws), v_q));
  perform pg_temp.as_user(n, format(
    $s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(ws), v_q));
  return v_q;
end $f$;
create function pg_temp.ask(n int, ws int, p_quote text, p_percent numeric, p_amount bigint) returns text language sql as $$
  select pg_temp.as_user(n, format($s$select public.prepare_quote_deposit_v1(%L, %L, %L, %L, pg_temp.today())::text$s$,
    pg_temp.u(ws), p_quote, p_percent, p_amount))
$$;
create function pg_temp.issue(p_quote text, p_revision text, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.issue_quote_deposit_v1(%L, %L, %L, %L)::text$s$,
    pg_temp.u(101), p_quote, p_revision, pg_temp.u(p_request)))
$$;
-- asked and issued in one step: the deposit invoice's id
create function pg_temp.deposit(p_quote text, p_percent numeric, p_amount bigint, p_request int) returns text language sql as $$
  select pg_temp.issue(p_quote, pg_temp.ask(1, 101, p_quote, p_percent, p_amount)::jsonb ->> 'draft_revision', p_request)::jsonb ->> 'invoice_id'
$$;
-- the whole of an invoice paid and confirmed on day [p_on], as the validator's confirmation leaves it
create function pg_temp.pay(p_invoice text, p_on timestamptz default now()) returns void language sql as $$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  select i.workspace_id, i.id, i.total_cents, 'exact', 'confirmed', p_on from public.invoices i where i.id = p_invoice::uuid
$$;
create function pg_temp.credit(p_invoice text, p_quantity text, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text$s$,
    pg_temp.u(101), i.id, pg_temp.u(p_request),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l)))
    from public.invoices i where i.id = p_invoice::uuid
$$;
create function pg_temp.prepare(p_quote text) returns jsonb language sql as $$
  select pg_temp.as_user(1, format($s$select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), p_quote))::jsonb
$$;
create function pg_temp.convert(p_quote text, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.convert_customer_quote_v1(%L, %L, %L, %L)::text$s$,
    pg_temp.u(101), p_quote, pg_temp.prepare(p_quote) ->> 'draft_revision', pg_temp.u(p_request)))
$$;
create function pg_temp.prepare_order(p_order text) returns jsonb language sql as $$
  select pg_temp.as_user(1, format($s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), p_order))::jsonb
$$;
-- net+tax=gross of every rate, highest first
create function pg_temp.vat(p_totals jsonb) returns text language sql as $$
  select string_agg((t ->> 'net_cents') || '+' || (t ->> 'vat_cents') || '=' || (t ->> 'gross_cents'), ' ' order by (t ->> 'percent')::numeric desc)
    from jsonb_array_elements(p_totals) t
$$;
create function pg_temp.vat_of(p_invoice text) returns text language sql as $$
  select pg_temp.vat(i.vat_totals) from public.invoices i where i.id = p_invoice::uuid
$$;
create function pg_temp.quote_deposit(p_quote text) returns jsonb language sql as $$
  select public.customer_quote_json(q) -> 'deposit' from public.customer_quotes q where q.id = p_quote::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the first example: 3,114.00 net at 20 %, 30 % ──
do $a$ begin
  perform set_config('q.a', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('3114', 301, 401))), false);
  perform set_config('p.a', pg_temp.ask(1, 101, current_setting('q.a'), 30, null), false);
end $a$;
select is(pg_temp.vat(current_setting('p.a')::jsonb #> '{preview,preview,vat_totals}'), '93420+18684=112104',
          'thirty percent of 3,736.80 is 934.20 and 186.84 of VAT');
select is(current_setting('p.a')::jsonb ->> 'context_changed', 'false', 'the preview is what was asked');
select is(pg_temp.ask(3, 101, current_setting('q.a'), 30, null) like 'ERR %', true, 'a member without the right asks none');
select is(pg_temp.ask(4, 101, current_setting('q.a'), 30, null) like 'ERR %', true, 'nor does somebody of another business');
select is(pg_temp.ask(4, 102, current_setting('q.a'), 30, null) like 'ERR DKQ01%', true, 'a quote of another business is unknown');
select is(pg_temp.ask(1, 101, current_setting('q.a'), null, 0) like 'ERR DKQ06%', true, 'a deposit of nothing is refused');
select is(pg_temp.ask(1, 101, current_setting('q.a'), null, 373680) like 'ERR DKQ06%', true, 'a deposit of the whole total is refused');
select is(pg_temp.ask(1, 101, current_setting('q.a'), 100, null) like 'ERR DKQ06%', true, 'and so is a hundred percent');
select is(pg_temp.ask(1, 101, current_setting('q.a'), 30, 100) like 'ERR DKQ06%', true, 'a share and an amount at once are refused');
do $a$ begin
  perform set_config('p.a', pg_temp.ask(1, 101, current_setting('q.a'), 30, null), false);
  perform set_config('i.a', pg_temp.issue(current_setting('q.a'), current_setting('p.a')::jsonb ->> 'draft_revision', 501), false);
  perform set_config('d.a', current_setting('i.a')::jsonb ->> 'invoice_id', false);
end $a$;
select is(pg_temp.vat_of(current_setting('d.a')), '93420+18684=112104', 'the deposit invoice carries its VAT');
select is(pg_temp.issue(current_setting('q.a'), current_setting('p.a')::jsonb ->> 'draft_revision', 501)::jsonb,
          current_setting('i.a')::jsonb || '{"replayed": true}', 'the same request gives the same answer');
select is((select count(*)::int from public.customer_quote_deposits where quote_id = current_setting('q.a')::uuid), 1, 'and one deposit');
select is(pg_temp.ask(1, 101, current_setting('q.a'), 10, null) like 'ERR DKQ03%', true, 'a second deposit is refused while one stands');
select is((select (l ->> 'label') || '|' || (l #>> '{commercial,deposit}')::jsonb::text from public.invoices i, jsonb_array_elements(i.lines) l
            where i.id = current_setting('d.a')::uuid),
          (select 'Acompte : devis ' || q.reference || ' (30 %)|{"for": "service", "role": "asked"}' from public.customer_quotes q
            where q.id = current_setting('q.a')::uuid), 'the line names the quote and the share');
select is((select status from public.customer_quotes where id = current_setting('q.a')::uuid), 'accepted', 'the quote is not converted by it');

-- unpaid: the final invoice waits, and says for which invoice
select is(pg_temp.prepare(current_setting('q.a')) #> '{preview,missing}', '["deposit_unpaid"]', 'an unpaid deposit stops the final invoice');
select is(pg_temp.prepare(current_setting('q.a')) #>> '{deposit,number}',
          (select number from public.invoices where id = current_setting('d.a')::uuid), 'which is named by its number');
select is(pg_temp.convert(current_setting('q.a'), 502), 'ERR DKI01 deposit_unpaid', 'and is not issued');
select is(pg_temp.quote_deposit(current_setting('q.a')) ->> 'state', 'unpaid', 'the quote says the deposit is unpaid');

-- paid: the rest
do $a$ begin
  -- the month before, for the VAT return below
  perform pg_temp.pay(current_setting('d.a'), pg_temp.last_month());
  perform set_config('r.a', pg_temp.prepare(current_setting('q.a'))::text, false);
end $a$;
select is(pg_temp.quote_deposit(current_setting('q.a')) ->> 'state', 'paid', 'the quote says it is paid');
select is(pg_temp.quote_deposit(current_setting('q.a')) ->> 'paid_on',
          (pg_temp.last_month() at time zone 'Europe/Paris')::date::text, 'and when');
select is(current_setting('r.a')::jsonb ->> 'context_changed', 'false', 'the rest is what was accepted less the deposit');
select is(current_setting('r.a')::jsonb ->> 'accepted_total_cents', '373680', 'the accepted total stays the accepted total');
do $a$ begin perform set_config('f.a', pg_temp.convert(current_setting('q.a'), 504)::jsonb ->> 'invoice_id', false); end $a$;
select is(pg_temp.vat_of(current_setting('f.a')), '217980+43596=261576', 'the rest is 2,179.80 and 435.96 of VAT');
select is((select (l ->> 'label') || '|' || (l ->> 'amount_cents') || '|' || (l #>> '{commercial,deposit,role}') || '|' || (l #>> '{commercial,deposit,invoice_id}')
             from public.invoices i, jsonb_array_elements(i.lines) with ordinality x (l, o) where i.id = current_setting('f.a')::uuid order by o desc limit 1),
          (select 'Moins facture d''acompte n° ' || number || '|-112104|deducted|' || id from public.invoices where id = current_setting('d.a')::uuid),
          'the last line takes the deposit off and names its invoice');
select is(pg_temp.as_user(1, format('select public.verify_invoice_signature(%L)', current_setting('f.a'))), 'verified', 'the final invoice''s signature verifies');

-- the VAT return: the deposit in the month of its payment, the rest in that of its own
do $v$ begin perform pg_temp.pay(current_setting('f.a')); end $v$;
select is((select sum(gross_cents - net_cents)::int from public.vat_return_amounts(pg_temp.u(101),
             (date_trunc('month', pg_temp.today()) - interval '1 month')::date, (date_trunc('month', pg_temp.today()) - interval '1 day')::date)),
          18684, 'VAT return: 186.84 in the month the deposit was paid');
select is((select sum(gross_cents - net_cents)::int from public.vat_return_amounts(pg_temp.u(101), date_trunc('month', pg_temp.today())::date,
             (date_trunc('month', pg_temp.today()) + interval '1 month - 1 day')::date)),
          43596, 'and 435.96 in the month the rest was paid');

-- ── the second and the third example: two rates ──
do $b$ begin
  perform set_config('q.b', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, 411), pg_temp.line('100', 302, 412))), false);
  perform set_config('d.b', pg_temp.deposit(current_setting('q.b'), 30, null, 511), false);
  perform pg_temp.pay(current_setting('d.b'));
  perform set_config('f.b', pg_temp.convert(current_setting('q.b'), 513)::jsonb ->> 'invoice_id', false);
  perform set_config('q.c', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, 421), pg_temp.line('100', 302, 422))), false);
  perform set_config('d.c', pg_temp.deposit(current_setting('q.c'), 33, null, 521), false);
  perform pg_temp.pay(current_setting('d.c'));
  perform set_config('f.c', pg_temp.convert(current_setting('q.c'), 523)::jsonb ->> 'invoice_id', false);
end $b$;
select is(pg_temp.vat_of(current_setting('d.b')), '3000+600=3600 3000+165=3165', '30 %: 36.00 and 31.65');
select is(pg_temp.vat_of(current_setting('f.b')), '7000+1400=8400 7000+385=7385', 'the rest: 84.00 and 73.85');
select is((select string_agg(t ->> 'gross_cents', '+' order by (t ->> 'percent')::numeric desc) || '=' || i.total_cents
             from public.invoices i, jsonb_array_elements(i.vat_totals) t where i.id = current_setting('d.c')::uuid group by i.total_cents),
          '3960+3482=7442', '33 %: 39.60 and 34.82, the missing cent to the largest remainder');
select is((select string_agg(t ->> 'gross_cents', '+' order by (t ->> 'percent')::numeric desc) || '=' || i.total_cents
             from public.invoices i, jsonb_array_elements(i.vat_totals) t where i.id = current_setting('f.c')::uuid group by i.total_cents),
          '8040+7068=15108', 'the rest: 80.40 and 70.68');

-- ── an amount, a part credited, then all of it ──
do $d$ begin
  perform set_config('q.d', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('1000', 301, 431))), false);
  perform set_config('d.d', pg_temp.deposit(current_setting('q.d'), null, 24000, 531), false);
  perform pg_temp.pay(current_setting('d.d'));
  perform set_config('t.credit', pg_temp.credit(current_setting('d.d'), '0.25', 533), false);
end $d$;
select is(pg_temp.vat_of(current_setting('d.d')), '20000+4000=24000', 'an amount of 240.00 is 200.00 and 40.00');
select is((select l ->> 'label' from public.invoices i, jsonb_array_elements(i.lines) l where i.id = current_setting('d.d')::uuid),
          (select 'Acompte : devis ' || reference from public.customer_quotes where id = current_setting('q.d')::uuid), 'an amount names no share');
select is(pg_temp.vat(pg_temp.prepare(current_setting('q.d')) #> '{preview,preview,vat_totals}'), '85000+17000=102000',
          'a quarter credited: 180.00 is taken off');
select is(pg_temp.credit(current_setting('d.d'), '0.75', 534) not like 'ERR%', true, 'the rest of the deposit is credited');
select is(pg_temp.quote_deposit(current_setting('q.d')), 'null'::jsonb, 'a deposit credited in full stands no more');
select is(pg_temp.vat(pg_temp.prepare(current_setting('q.d')) #> '{preview,preview,vat_totals}'), '100000+20000=120000', 'and nothing is taken off');
select ok(pg_temp.deposit(current_setting('q.d'), 50, null, 535) ~ '^[0-9a-f-]{36}$', 'the quote may have a new one');

-- ── a void deposit ──
do $e$ begin
  perform set_config('q.e', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, 441))), false);
  perform set_config('d.e', pg_temp.deposit(current_setting('q.e'), 30, null, 541), false);
  set local session_replication_role = replica;
  update public.invoices set voided_at = now() where id = current_setting('d.e')::uuid;
  set local session_replication_role = origin;
end $e$;
select is(pg_temp.quote_deposit(current_setting('q.e')), 'null'::jsonb, 'a void deposit stands no more');
select is(pg_temp.prepare(current_setting('q.e')) #>> '{preview,preview,total_cents}', '12000', 'and is not taken off');

-- ── through the order ──
do $o$ declare v jsonb; begin
  perform set_config('q.o', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, 451), pg_temp.line('100', 302, 452))), false);
  v := pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L)::text$s$, pg_temp.u(101), current_setting('q.o')))::jsonb;
  perform set_config('o.o', v ->> 'order_id', false);
  perform set_config('t.confirm', pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), current_setting('o.o'))), false);
  perform set_config('d.o', pg_temp.deposit(current_setting('q.o'), 30, null, 551), false);
  perform pg_temp.pay(current_setting('d.o'));
end $o$;
select is(current_setting('t.confirm') not like 'ERR%', true, 'the order is confirmed');
select is((select public.customer_order_json(o) #>> '{deposit,invoice_id}' from public.customer_orders o where o.id = current_setting('o.o')::uuid),
          current_setting('d.o'), 'the order names the deposit');
select is(pg_temp.vat(pg_temp.prepare_order(current_setting('o.o')) #> '{preview,preview,vat_totals}'), '7000+1400=8400 7000+385=7385',
          'the order''s invoice takes the deposit off');
select is(pg_temp.prepare_order(current_setting('o.o')) ->> 'context_changed', 'false', 'which is what the order froze less the deposit');
-- amended: the reduced rate falls below its deposit
create function pg_temp.amend(p_order text, p_revision int, p_lines jsonb) returns text language plpgsql as $f$
declare v_o public.customer_orders; v_r public.customer_order_revisions;
begin
  perform pg_temp.as_user(1, format($s$select public.amend_customer_order_v1(%L, %L)::text$s$, pg_temp.u(101), p_order));
  select * into v_o from public.customer_orders where id = p_order::uuid;
  select * into v_r from public.customer_order_revisions where order_id = v_o.id and status = 'draft';
  perform pg_temp.as_user(1, format($s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, null, null, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), p_order, v_r.draft_version, v_o.subject_member_id, p_lines::text));
  select * into v_r from public.customer_order_revisions where id = v_r.id;
  return pg_temp.as_user(1, format($s$select public.confirm_customer_order_v1(%L, %L, %s, %s)::text$s$, pg_temp.u(101), p_order, v_r.revision, v_r.draft_version));
end $f$;
select is(pg_temp.amend(current_setting('o.o'), 2, jsonb_build_array(pg_temp.line('100', 301, 451), pg_temp.line('10', 302, 452))) not like 'ERR%',
          true, 'the order is amended');
select is(pg_temp.prepare_order(current_setting('o.o')) #> '{preview,missing}', '["deposit_exceeds"]',
          'a rate the deposit is larger than stops the final invoice');
select is(pg_temp.amend(current_setting('o.o'), 3, jsonb_build_array(pg_temp.line('100', 301, 451), pg_temp.line('50', 302, 452))) not like 'ERR%',
          true, 'the order is amended again');
do $o$ begin
  perform set_config('f.o', pg_temp.as_user(1, format($s$select public.invoice_customer_order_v1(%L, %L, %L, %L)::text$s$, pg_temp.u(101),
    current_setting('o.o'), pg_temp.prepare_order(current_setting('o.o')) ->> 'draft_revision', pg_temp.u(553)))::jsonb ->> 'invoice_id', false);
end $o$;
select is(pg_temp.vat_of(current_setting('f.o')), '7000+1400=8400 2000+110=2110', 'the order in force less the deposit is invoiced');
select is(pg_temp.ask(1, 101, current_setting('q.o'), 30, null) like 'ERR DKQ03%', true, 'a quote that is invoiced has no deposit any more');

-- ── another country, and the draft that only changes through its quote ──
do $g$ begin
  perform set_config('q.g', pg_temp.quote(4, 102, jsonb_build_array(pg_temp.line('100', 303, 461))), false);
  perform set_config('q.h', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, 471))), false);
  perform pg_temp.ask(1, 101, current_setting('q.h'), 30, null);
end $g$;
select is(pg_temp.ask(4, 102, current_setting('q.g'), 30, null), 'ERR DKQ18 {"reason": "country", "country": "IT"}', 'another country is refused with a code of its own');
select throws_ok(format('update public.standalone_invoice_drafts set due_on = due_on where deposit_quote_id = %L', current_setting('q.h')),
                 'DKQ09', null, 'the deposit''s draft changes only through the quote');
select is(pg_temp.issue(current_setting('q.h'), '99', 561) like 'ERR DKQ02%', true, 'a draft changed since its preview is not issued');
select is((select count(*)::int from public.stock_movements where workspace_id = pg_temp.u(101)), 0, 'a deposit moves no stock');

-- ── a payment that awaits its approval pays nothing yet ──
-- business 101's quote of ten pieces at 100.00, VAT included, with a deposit of 300.00
create function pg_temp.ten(p_id int) returns text language sql as $$
  select pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('100', 301, p_id) || '{"quantity": "10", "basis": "gross"}'))
$$;
-- [p_pieces] of an invoice's goods line given back, and its deduction line too when asked
create function pg_temp.give_back(p_invoice text, p_pieces int, p_deposit boolean, p_request int) returns text language sql as $$
  select pg_temp.as_user(1, format($s$select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text$s$, pg_temp.u(101), i.id, pg_temp.u(p_request),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', case when l #> '{commercial,deposit}' is null then p_pieces else 1 end::text))
       from jsonb_array_elements(i.lines) l
      where case when l #> '{commercial,deposit}' is null then p_pieces > 0 else p_deposit end)))
    from public.invoices i where i.id = p_invoice::uuid
$$;
-- one command as the server itself: ok, or ERR with the state and the detail
create function pg_temp.as_server(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || ' ' || coalesce(d, '');
end $f$;
create function pg_temp.credited(p_invoices text[]) returns bigint language sql as $$
  select -sum(total_cents) from public.invoices where credit_of_invoice_id = any (p_invoices::uuid[]) and voided_at is null
$$;
do $t$ begin
  perform set_config('q.t', pg_temp.ten(481), false);
  perform set_config('d.t', pg_temp.deposit(current_setting('q.t'), null, 30000, 581), false);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), current_setting('d.t')::uuid, 30000, 'exact', 'pending');
end $t$;
select is(pg_temp.prepare(current_setting('q.t')) #> '{preview,missing}', '["deposit_unpaid"]', 'a payment that awaits its approval takes nothing off');
select is(pg_temp.quote_deposit(current_setting('q.t')) - array['invoice_id', 'number', 'asked_on', 'due_on', 'percent', 'net_minor', 'vat_minor', 'currency'],
          '{"state": "awaiting_approval", "due_minor": 30000, "amount_minor": 30000, "credited_minor": 0, "given_up_minor": 0, "paid_on": null}', 'and the quote says it is awaited');
update public.invoice_matches set status = 'confirmed' where invoice_id = current_setting('d.t')::uuid;
select is(pg_temp.prepare(current_setting('q.t')) #>> '{preview,preview,total_cents}', '70000', 'approved, it is taken off');
do $k$ begin
  perform set_config('q.k', pg_temp.ten(491), false);
  perform set_config('d.k', pg_temp.deposit(current_setting('q.k'), null, 30000, 591), false);
  perform pg_temp.as_user(1, format($s$select public.record_standalone_payment_v1(%L, %L, 30000, '', 'bank_transfer', pg_temp.today(), array[%L]::uuid[], %L)::text$s$,
    pg_temp.u(101), (select member_id from public.invoices where id = current_setting('d.k')::uuid), current_setting('d.k'), pg_temp.u(592)));
end $k$;
select is(pg_temp.quote_deposit(current_setting('q.k')) ->> 'state', 'awaiting_approval', 'a payment recorded for it and not decided is awaited too');

-- ── everything given back in two parts: 1,000.00 and not a cent more ──
do $t$ begin
  perform set_config('f.t', pg_temp.convert(current_setting('q.t'), 582)::jsonb ->> 'invoice_id', false);
  perform pg_temp.pay(current_setting('f.t'));
  perform set_config('n.t', (select number from public.invoices where id = current_setting('f.t')::uuid), false);
end $t$;
select is(pg_temp.credit(current_setting('d.t'), '1', 583), 'ERR DKI01 deposit_deducted:' || current_setting('n.t'),
          'a deposit an invoice took off is not credited beside it');
select is(pg_temp.as_server(format('select public.invoice_credit_note_whole_core(%L, %L, m, %L) from public.members m where m.id = %L',
            pg_temp.u(101), current_setting('d.t'), pg_temp.u(584), pg_temp.u(201))), 'ERR DKI01 deposit_deducted:' || current_setting('n.t'), 'nor whole by the server');
do $t$ begin
  set local session_replication_role = replica;
  delete from public.invoice_matches where invoice_id = current_setting('d.t')::uuid;
  set local session_replication_role = origin;
end $t$;
select is(replace(pg_temp.as_user(1, format('select public.void_invoice(%L)', current_setting('d.t'))), 'ERR DKI04 ', '')::jsonb,
          jsonb_build_object('reason', 'deposit_deducted', 'number', current_setting('n.t')), 'nor marked void');
do $t$ begin perform pg_temp.pay(current_setting('d.t')); end $t$;
select is(pg_temp.give_back(current_setting('f.t'), 10, false, 585), 'ERR DKI01 deposit_line', 'the goods alone are more than the invoice');
select is(pg_temp.give_back(current_setting('f.t'), 0, true, 586), 'ERR DKI01 deposit_line', 'the deduction alone is no credit');
select is(pg_temp.give_back(current_setting('f.t'), 7, false, 587) not like 'ERR%', true, 'seven pieces come back: the amount of the final invoice');
select is(pg_temp.credit(current_setting('d.t'), '1', 588) like 'ERR DKI01 deposit_deducted:%', true, 'its deduction line stands, so the deposit does');
do $t$ begin perform set_config('z.t', pg_temp.give_back(current_setting('f.t'), 3, true, 589), false); end $t$;
select is((select total_cents || ' ' || pg_temp.vat(vat_totals) from public.invoices where id = (current_setting('z.t')::jsonb ->> 'invoice_id')::uuid),
          '0 0+0=0', 'the last three with the deduction line come to nothing');
select is(pg_temp.as_user(1, format('select public.verify_invoice_signature(%L)', current_setting('z.t')::jsonb ->> 'invoice_id')), 'verified', 'and are signed as any');
insert into public.sites (id, workspace_id, name, country_code, is_default) values (pg_temp.u(901), pg_temp.u(101), 'Main', 'FR', true);
select is((select p ->> 'kind' from jsonb_array_elements(pg_temp.as_user(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101),
              pg_temp.u(901), pg_temp.today(), pg_temp.today()))::jsonb -> 'postings') p
            where p ->> 'document_id' = current_setting('z.t')::jsonb ->> 'invoice_id' and p ->> 'journal' = 'sales'), 'credit_note', 'and are posted as a credit note');
select is(pg_temp.credit(current_setting('d.t'), '1', 590) not like 'ERR%', true, 'then the deposit is given back');
select is(pg_temp.credited(array[current_setting('f.t'), current_setting('d.t')]), 100000::bigint, 'in all exactly what was paid');

-- ── the customer keeps three pieces, which the deposit paid ──
do $k$ begin
  perform pg_temp.pay(current_setting('d.k'));
  perform set_config('f.k', pg_temp.convert(current_setting('q.k'), 593)::jsonb ->> 'invoice_id', false);
  perform pg_temp.pay(current_setting('f.k'));
  perform pg_temp.give_back(current_setting('f.k'), 7, false, 594);
end $k$;
select is(pg_temp.credited(array[current_setting('f.k'), current_setting('d.k')]), 70000::bigint, 'seven pieces of ten are given back');
select is(pg_temp.give_back(current_setting('f.k'), 1, false, 595), 'ERR DKI01 deposit_line', 'an eighth comes back only with the deduction line');
select is(pg_temp.credit(current_setting('d.k'), '1', 596) like 'ERR DKI01 deposit_deducted:%', true, 'and the deposit that paid the other three stays');

-- ── a credit note is marked void only while the deposit is where it left it ──
create function pg_temp.void(p_invoice text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.void_invoice(%L)', p_invoice))
$$;
-- a deposit of 300.00 paid and taken off a paid final invoice, everything of which is given back: q, d, f and the credit c
create function pg_temp.returned(p_id int) returns jsonb language plpgsql as $f$
declare q text; d text; f text;
begin
  q := pg_temp.ten(p_id);
  d := pg_temp.deposit(q, null, 30000, p_id + 1);
  perform pg_temp.pay(d);
  f := pg_temp.convert(q, p_id + 2)::jsonb ->> 'invoice_id';
  perform pg_temp.pay(f);
  return jsonb_build_object('d', d, 'f', f, 'c', pg_temp.give_back(f, 10, true, p_id + 3)::jsonb ->> 'invoice_id');
end $f$;
do $x$ begin
  perform set_config('x.v', pg_temp.returned(601)::text, false);
  perform set_config('x.e', pg_temp.credit(current_setting('x.v')::jsonb ->> 'd', '1', 606)::jsonb ->> 'number', false);
  perform set_config('x.w', pg_temp.returned(611)::text, false);
  perform set_config('q.p', pg_temp.ten(621), false);
  perform set_config('d.p', pg_temp.deposit(current_setting('q.p'), null, 30000, 622), false);
  perform pg_temp.pay(current_setting('d.p'));
  perform set_config('c.p', pg_temp.credit(current_setting('d.p'), '0.25', 623)::jsonb ->> 'invoice_id', false);
  perform set_config('f.p', pg_temp.convert(current_setting('q.p'), 624)::jsonb ->> 'number', false);
end $x$;
select is(pg_temp.void(current_setting('x.v')::jsonb ->> 'c'),
          'ERR DKI04 ' || jsonb_build_object('reason', 'deposit_deducted', 'number', current_setting('x.e'))::text,
          'the deposit was given back since: the credit note that gave its line back stays');
select is(pg_temp.void(current_setting('x.w')::jsonb ->> 'c'), 'ok', 'the deposit was not given back: it may go');
select is(pg_temp.credit(current_setting('x.w')::jsonb ->> 'd', '1', 616) like 'ERR DKI01 deposit_deducted:%', true, 'and the deposit counts as taken off again');
select is(pg_temp.void(current_setting('c.p')),
          'ERR DKI04 ' || jsonb_build_object('reason', 'deposit_deducted', 'number', current_setting('f.p'))::text,
          'a credit note of the deposit that the final invoice reckoned with stays');

-- ── how it is shared: goods and services apart, a tie to the first line, the same each time ──
create function pg_temp.frozen(p_id int, p_gross int, p_supply text) returns jsonb language sql as $$
  select jsonb_build_object('vat_percent', 20, 'vat_category', 'S', 'commercial', jsonb_build_object('line_id', pg_temp.u(p_id),
    'supply', p_supply, 'amounts', jsonb_build_object('gross_minor', p_gross::text)))
$$;
select is((select string_agg((s ->> 'for') || ' ' || (s ->> 'gross_minor'), ', ' order by o)
             from jsonb_array_elements(public.quote_deposit_split(jsonb_build_array(pg_temp.frozen(1, 50, 'goods'), pg_temp.frozen(2, 50, 'general')),
                                                                  '[]', 33)) with ordinality x (s, o)),
          'goods 17, service 16', 'goods and services of one rate are two lines; the odd cent of a tie goes to the first');
select is(public.quote_deposit_split(jsonb_build_array(pg_temp.frozen(1, 1, 'goods'), pg_temp.frozen(2, 999, 'general')), '[]', 100)
            #>> '{0,for}', 'service', 'a part of no cent makes no line');

-- ── the word: arrhes only for a private customer, in France ──
select is(public.deposit_document_label(public.quote_deposit_subject('Q-1', 12.5, 'fr'), 'fr', true), 'Arrhes : devis Q-1 (12,5 %)', 'arrhes in French');
select is(public.deposit_deduction_label('INV-1', 'de', false), 'Abzüglich Anzahlungsrechnung Nr. INV-1', 'the deduction in German');
do $w$ begin
  perform set_config('m.c', pg_temp.as_user(1, format($s$select public.billing_customer_create_v1(%L, '{"first_name": "Lea", "last_name": "Roux", "street": "2 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}'::jsonb, 'consumer')::text$s$, pg_temp.u(101))), false);
  perform set_config('m.b', (select subject_member_id::text from public.customer_quotes where id = current_setting('q.h')::uuid), false);
end $w$;
select is(public.quote_deposit_is_arrhes(pg_temp.u(101), current_setting('m.b')::uuid), false, 'a business customer pays an acompte');
select is(public.quote_deposit_is_arrhes(pg_temp.u(101), current_setting('m.c')::uuid), true, 'a private customer pays arrhes');

-- ── the language of the paper (1585): the customer's own, else the business's, else the country's ──
do $l$ begin
  update public.workspaces set default_locale = 'fr' where id = pg_temp.u(101);
  perform set_config('q.l', pg_temp.quote(1, 101, jsonb_build_array(pg_temp.line('1000', 301, 471))), false);
  perform set_config('q.p', (pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('m.c'), jsonb_build_array(pg_temp.line('1000', 301, 472))))::jsonb ->> 'quote_id'), false);
  perform pg_temp.as_user(1, format($s$select public.send_customer_quote_v1(%L, %L, 1, 1)::text$s$, pg_temp.u(101), current_setting('q.p')));
  perform pg_temp.as_user(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), current_setting('q.p')));
  -- both customers read German
  insert into public.member_preference_overrides (member_id, preferences)
  select subject_member_id, '{"preferred_locale": "de"}' from public.customer_quotes
   where id in (current_setting('q.l')::uuid, current_setting('q.p')::uuid);
  update public.members m set status = m.status from public.member_preference_overrides o where o.member_id = m.id;
  perform set_config('d.l', pg_temp.deposit(current_setting('q.l'), 30, null, 691), false);
  perform set_config('d.p', pg_temp.deposit(current_setting('q.p'), 30, null, 692), false);
  perform pg_temp.pay(current_setting('d.l'));
  perform pg_temp.pay(current_setting('d.p'));
  perform set_config('f.l', pg_temp.convert(current_setting('q.l'), 693)::jsonb ->> 'invoice_id', false);
  perform set_config('f.p', pg_temp.convert(current_setting('q.p'), 694)::jsonb ->> 'invoice_id', false);
end $l$;
create function pg_temp.last_label(p_invoice text) returns text language sql as $$
  select i.document_language || ': ' || (i.lines -> -1 ->> 'label') from public.invoices i where i.id = p_invoice::uuid
$$;
select is(pg_temp.last_label(current_setting('f.l')),
          (select 'de: Abzüglich Anzahlungsrechnung Nr. ' || number from public.invoices where id = current_setting('d.l')::uuid),
          'a French business, a customer who reads German: the line that takes the deposit off is German like the paper');
select is(pg_temp.last_label(current_setting('f.p')),
          (select 'de: Abzüglich Arrhes-Rechnung Nr. ' || number from public.invoices where id = current_setting('d.p')::uuid),
          'and so is the one that takes arrhes off');
select is(pg_temp.last_label(current_setting('d.l')),
          (select 'de: ' || public.deposit_document_label(public.quote_deposit_subject(q.reference, 30, 'de'), 'de', false)
             from public.customer_quotes q where q.id = current_setting('q.l')::uuid), 'the deposit invoice words its own line alike');
select is(pg_temp.last_label(current_setting('f.a')),
          (select 'fr: Moins facture d''acompte n° ' || number from public.invoices where id = current_setting('d.a')::uuid),
          'a customer without a language, a business that has chosen none: the line is in the language of the country, as its paper');

-- ── a rate that changed since the preview: reviewed first ──
do $r$ begin
  perform set_config('p.h', pg_temp.ask(1, 101, current_setting('q.h'), 30, null), false);
  update public.vat_rates set percent = 21 where id = pg_temp.u(301);
end $r$;
select is(pg_temp.issue(current_setting('q.h'), current_setting('p.h')::jsonb ->> 'draft_revision', 571) like 'ERR DKQ08%', true,
          'a deposit whose VAT differs from what was accepted is not issued unread');
select is(pg_temp.ask(1, 101, current_setting('q.h'), 30, null)::jsonb ->> 'context_changed', 'true', 'its preview says so');

select * from finish();
rollback;
