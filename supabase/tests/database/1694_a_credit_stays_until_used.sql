-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A credit is used up by the invoice that holds it. Rolled back.
--
-- Worked out by hand, with a monthly fee of 50.00: a payment of 200.00 (P) leaves 150.00 to the customer, an approved expense of
-- 87.50 (E) leaves 37.50, a payment of 50.00 (Q) leaves nothing. PN and EN are P and E with a credit note of the month as it was
-- made before: 50.00 to pay and 200.00 or 87.50 to give back.
begin;
select plan(73);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005943' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'fees-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 12) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags, vat_id)
values (pg_temp.u(101), 'Atelier', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000',
        'vat_registered', 'REG-FR', now(), '{"subscription_auto": true, "subscription_advance_days": 0, "usage_auto": true}',
        '{"invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "usageInvoices": true, "services": true, "purchases": true, "paymentReminders": true, "dunning": true, "reminderEmail": true,
          "bankImport": true, "accountingBook": true, "accountingPeriods": true}', 'FR123456789');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(101), 'Synthetic standard', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (pg_temp.u(101), 0, 50, 5000, 1000), (pg_temp.u(101), 50, 100, 10000, 1000);
update public.profiles set display_name = 'Person ' || ltrim(right(id::text, 2),'0'), first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 1),
       country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-C'
 where id in (select pg_temp.u(n) from generate_series(1, 12) n);
delete from public.members where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', pct, 'blocked', '2020-01-01', 'business'
  from (values (1, 0), (2, 100), (3, 50), (4, 50), (5, 50), (6, 50), (7, 50), (8, 50), (9, 50), (10, 50), (11, 0), (12, 0)) as s(n, pct);
create function pg_temp.first(p_months int) returns date language sql as $f$
  select (date_trunc('month', public.workspace_today(pg_temp.u(101))) + make_interval(months => p_months))::date $f$;
create function pg_temp.month() returns text language sql as $f$ select to_char(pg_temp.first(-1), 'YYYY-MM') $f$;
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent, created_at)
select pg_temp.u(101), pg_temp.u(m), 'credit', cat, case cat when 'payment' then 'Transfer' else 'Train ticket' end, cents, pg_temp.month(), 0, now() - interval '1 hour'
  from (values (203, 'expense', 8750), (204, 'expense', 8750), (205, 'payment', 20000), (206, 'payment', 5000), (207, 'payment', 20000),
               (208, 'payment', 20000), (209, 'expense', 8750), (210, 'payment', 5000)) v(m, cat, cents);

create function pg_temp.issue(p_by int, p_member int, p_kind text, p_replaces uuid default null) returns text language sql as $f$
  select pg_temp.run_as(p_by, format('select public.create_invoice(%L, %L, %L, %L, false, %L)', pg_temp.u(101), pg_temp.u(p_member), pg_temp.month(), p_replaces, p_kind)) $f$;
-- one step of the night run, with the mark the run sets
create function pg_temp.try(p_member int, p_kind text) returns boolean language plpgsql as $f$
declare v boolean;
begin
  perform set_config('deskilo.billing_run', pg_temp.u(101)::text, true);
  v := public.billing_invoice_try(pg_temp.u(101), pg_temp.u(p_member), pg_temp.month(), p_kind, false);
  perform set_config('deskilo.billing_run', '', true);
  return v;
end $f$;
-- the standing invoices of a member for the month: kind, amount and the name of who issued it
create function pg_temp.standing(p_member int) returns text language sql as $f$
  select coalesce(string_agg(i.kind || ' ' || i.total_cents || ' ' || i.issuer_name, ', ' order by i.kind), 'none')
    from public.invoices i where i.member_id = pg_temp.u(p_member) and i.period = pg_temp.month() and i.voided_at is null $f$;
create function pg_temp.total(p_member int) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.preview_invoice(%L, %L, %L) ->> ''total_cents''', pg_temp.u(101), pg_temp.u(p_member), pg_temp.month())) $f$;


create function pg_temp.q(p text) returns text language sql as $f$ select pg_temp.run_as(1, p) $f$;
create function pg_temp.figs(p int, p_what text) returns text language sql as $f$
 select case p_what
  when 'statement' then pg_temp.q(format('select public.member_statement(%L,%L)->>''balance_cents''', pg_temp.u(p), pg_temp.month()))
  when 'preview' then pg_temp.total(p)
  when 'account' then pg_temp.q(format('select concat_ws('' '', ''credit'', a->>''credit_cents'', ''open'', a->>''open_total_cents'', ''refund'', a->>''refunds_due_cents'', ''net'', a->>''net_position_cents'') from public.member_account(%L) a', pg_temp.u(p)))
  when 'customer' then pg_temp.q(format('select coalesce((select string_agg(concat_ws('' '', ''due'', c->>''still_due_cents'', ''credit'', c->>''unapplied_cents'', ''balance'', c->>''balance_cents''), '';'') from jsonb_array_elements(s->''currencies'') c), ''none'') from public.customer_statement_v1(%L,%L,%L) s', pg_temp.u(101), pg_temp.u(p), public.workspace_today(pg_temp.u(101))))
  when 'left' then (select string_agg(public.payment_left_cents(id)::text, ',') from public.ledger_entries where member_id = pg_temp.u(p) and kind='credit')
  when 'list' then pg_temp.q(format('select string_agg(m->>''total_cents'', '','') from jsonb_array_elements(public.preview_invoices_v1(%L,%L,array[%L]::uuid[])->''members'') m', pg_temp.u(101), pg_temp.month(), pg_temp.u(p)))
  when 'next' then (select coalesce(string_agg((l->>'kind')||' '||(l->>'amount_cents'),','),'none') from (select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role','authenticated','aal','aal2')::text, true)) c, jsonb_array_elements(public.invoice_lines_for(pg_temp.u(p), to_char(pg_temp.first(0),'YYYY-MM'), 'full')) l)
 end $f$;
create function pg_temp.all_figs(p int) returns text language sql as $f$ select string_agg(w||'='||coalesce(pg_temp.figs(p,w),'null'), ' | ') from unnest(array['statement','preview','list','account','customer','left','next']) w $f$;

create function pg_temp.led(p int) returns uuid language sql as $f$ select id from public.ledger_entries where member_id = pg_temp.u(p) and kind='credit' and description in ('Transfer','Train ticket') $f$;
create function pg_temp.inv(p int) returns uuid language sql as $f$ select id from public.invoices where member_id = pg_temp.u(p) and voided_at is null and kind <> 'usage' $f$;
create function pg_temp.match(p int, res text, amt int) returns text language sql as $f$
  select pg_temp.q(format('select public.match_invoice(%L, %L, %L, '''', %L)::text', pg_temp.inv(p), pg_temp.led(p), res, amt)) $f$;
create function pg_temp.trymove(p int) returns text language plpgsql as $f$
declare v text;
begin
  begin
    perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform public.move_payment_credit_v1(pg_temp.led(p), pg_temp.u(211), 'wrong person', gen_random_uuid());
    raise exception 'MOVED %', public.member_account(pg_temp.u(p)) ->> 'net_position_cents';
  exception when others then v := sqlerrm; end;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create function pg_temp.pcm(p int) returns text language sql as $f$
  select coalesce(string_agg(kind||' '||what||' '||amount_cents, ', ' order by kind, what), 'none') from public.period_check_moves(pg_temp.u(101), now() - interval '2 days', now() + interval '1 day') where member_id = pg_temp.u(p) $f$;
-- a credit note of the month the old way: the lines of the month without the rule and without the id of the entry
create function pg_temp.old_note(p int) returns text language plpgsql as $f$
declare v text; d text := pg_get_functiondef('public.invoice_lines_for(uuid,text,text)'::regprocedure); r boolean;
begin
  create or replace function public.invoice_lines_for(p_member_id uuid, p_period text, p_kind text) returns jsonb language sql stable security definer set search_path to 'public' as $g$
    select coalesce(jsonb_agg((l - 'credit_id') order by o), '[]'::jsonb) from jsonb_array_elements(public.invoice_lines_for(p_member_id, p_period)) with ordinality x(l, o)
     where (p_kind = 'usage') = (l ->> 'kind' <> 'subscription') $g$;
  r := pg_temp.try(p, 'usage');
  execute d;
  return r::text;
end $f$;

create function pg_temp.hold(p int) returns text language sql as $f$
  select coalesce((select i.kind || ' ' || i.total_cents from public.invoices i where i.id = public.credit_held_by(pg_temp.led(p))), 'free') $f$;
create function pg_temp.state(p int) returns jsonb language sql as $f$ select public.invoice_dunning_state_core(pg_temp.inv(p), now() + interval '90 days') $f$;

-- ── before the invoice ──
select is(pg_temp.total(205) || ' ' || pg_temp.figs(205, 'list'), '5000 5000', 'P: both previews name the fee alone, as the invoice will');
select is(pg_temp.total(203) || ' ' || pg_temp.figs(203, 'list'), '5000 5000', 'E: so do they for an expense larger than the fee');
select is(pg_temp.total(206), '0', 'Q: credits that fit stay on the invoice, as before');
select is(pg_temp.figs(203, 'account'), 'credit 8750 open 0 refund 0 net 8750', 'an approved expense is a credit on the account');

select lives_ok($$ select pg_temp.try(m, 'subscription') from unnest(array[203, 204, 205, 206, 207]) m $$, 'the night run invoices the fees');
select is(pg_temp.try(205, 'usage')::text || pg_temp.try(203, 'usage')::text, 'falsefalse', 'credits alone make no document');
select is(pg_temp.old_note(207) || pg_temp.old_note(204), 'truetrue', 'two credit notes of the month as they were made before');
select ok(pg_temp.issue(1, 208, 'full') not like 'ERR%' and pg_temp.issue(1, 209, 'full') not like 'ERR%' and pg_temp.issue(1, 210, 'full') not like 'ERR%', 'three whole months by hand');

-- ── what is left of each credit ──
select is(pg_temp.standing(208) || ', ' || pg_temp.standing(209) || ', ' || pg_temp.standing(210), 'full 5000 Person 1, full 5000 Person 1, full 0 Person 1',
  'a whole month leaves out credits larger than its charges, and keeps credits that fit');
select is(pg_temp.figs(205, 'account'), 'credit 20000 open 5000 refund 0 net 15000', 'P: 200.00 less 50.00');
select is(pg_temp.figs(203, 'account'), 'credit 8750 open 5000 refund 0 net 3750', 'E: 87.50 less 50.00');
select is(pg_temp.figs(206, 'account'), 'credit 5000 open 5000 refund 0 net 0', 'Q: 50.00 less 50.00');
select is(pg_temp.figs(207, 'account') || ' | ' || pg_temp.figs(204, 'account'), 'credit 0 open 5000 refund 20000 net 15000 | credit 0 open 5000 refund 8750 net 3750',
  'PN and EN: the same amounts, through the credit note');
select is(pg_temp.figs(205, 'customer') || ' | ' || pg_temp.figs(203, 'customer'), 'due 5000 credit 20000 balance -15000 | due 5000 credit 8750 balance -3750',
  'the customer statement names the invoice and the whole credit');
select is(pg_temp.figs(207, 'customer') || ' | ' || pg_temp.figs(204, 'customer'), 'due -15000 credit 0 balance -15000 | due -3750 credit 0 balance -3750',
  'and no credit a credit note holds');
select is(concat_ws(' ', pg_temp.figs(205, 'left'), pg_temp.figs(203, 'left'), pg_temp.figs(206, 'left'), pg_temp.figs(207, 'left'), pg_temp.figs(204, 'left'), pg_temp.figs(210, 'left')),
  '20000 8750 5000 0 0 0', 'what is left of each credit');
select is(pg_temp.pcm(205) || ' | ' || pg_temp.pcm(203) || ' | ' || pg_temp.pcm(204), 'credit received 20000, invoice invoiced 5000 | credit credited 8750, invoice invoiced 5000 | invoice credited -8750, invoice invoiced 5000',
  'neither leaves the account as deducted, and a month with its old credit note reads as before');
select is(public.period_check_receivables(pg_temp.u(101), (select min(site_id::text)::uuid from public.invoices where workspace_id = pg_temp.u(101)), now() - interval '1 day', now() + interval '1 day') ->> 'state',
  'clean', 'the check of the period adds up');
select is(pg_temp.figs(203, 'next'), 'subscription 5000', 'the next month does not take the expense off its fee');

-- ── what the desk reads of a payment that waits to be assigned: the payment, no match that takes it, no invoice that holds it ──
create function pg_temp.waits(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format($q$
    select coalesce(string_agg(right(le.member_id::text, 3) || ' ' || le.amount_cents, ', ' order by le.member_id), 'none') from public.ledger_entries le
     where le.workspace_id = %L and le.kind = 'credit' and le.category = 'payment' and le.member_id in (%L, %L, %L)
       and not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = le.id)
       and not exists (select 1 from public.invoices i, jsonb_array_elements(i.lines) l where l ->> 'credit_id' = le.id::text and i.voided_at is null)$q$,
    pg_temp.u(101), pg_temp.u(205), pg_temp.u(206), pg_temp.u(210))) $f$;
select is(pg_temp.waits(1), '205 20000, 206 5000', 'the desk reads P and Q as payments to assign, and not the one an invoice holds');
select is(pg_temp.waits(4), 'none', 'another member reads none of them');

-- ── nobody is reminded who owes nothing on the whole ──
select is(pg_temp.state(206) ->> 'hold' || ' ' || coalesce(pg_temp.state(206) ->> 'level_due', 'none'), 'in_credit none', 'Q: who paid exactly what they owe is not asked to pay');
select is(pg_temp.q(format('select public.record_invoice_reminder(%L)::text', pg_temp.inv(206))), 'ERR DKI06', 'nor by hand');
create function pg_temp.by_mail(p uuid) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    v := public.begin_reminder_email_v1(pg_temp.u(101), p, 1, 'en', gen_random_uuid())::text;
  exception when others then v := sqlerrm; end;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
select is(pg_temp.by_mail(pg_temp.inv(206)), 'this invoice is on hold: in_credit', 'nor by e-mail');

-- customers with one invoice of 50.00 due yesterday, and what stands beside it
insert into public.members (id, workspace_id, status) select pg_temp.u(n), pg_temp.u(101), 'customer' from generate_series(221, 227) n;
create function pg_temp.bill(p int, p_number text, p_cents int default 5000) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name,
                               signature, kind, source, service_date, due_on, issued_at)
  values (md5(p_number)::uuid, pg_temp.u(101), pg_temp.u(p), pg_temp.u(201), p_number, 'Course', '[]', p_cents, 'EUR', 'C', 'Atelier', 'O', 'sig', 'full', 'standalone',
          public.workspace_today(pg_temp.u(101)) - 30, public.workspace_today(pg_temp.u(101)) - 1, now() - interval '30 days') $f$;
create function pg_temp.pays(p int, p_cents int, p_event uuid default null) returns uuid language sql as $f$
  insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, event_id, allocation_mode, created_at)
  values (pg_temp.u(101), pg_temp.u(p), 'credit', 'payment', 'Transfer', p_cents, to_char(pg_temp.first(0), 'YYYY-MM'), p_event, 'explicit', now() - interval '1 hour') returning id $f$;
create function pg_temp.says(p_number text) returns text language sql as $f$
  select coalesce(s ->> 'hold', 'none') || ' ' || coalesce(s ->> 'level_due', 'none') from public.invoice_dunning_state_core(md5(p_number)::uuid, now() + interval '1 minute') s $f$;
do $$ begin
  perform pg_temp.bill(221, 'EVEN'); perform pg_temp.pays(221, 5000);
  perform pg_temp.bill(222, 'CENT'); perform pg_temp.pays(222, 4999);
end $$;
select is(pg_temp.says('EVEN'), 'in_credit none', '50.00 owed and 50.00 paid, not assigned: no reminder');
select is(pg_temp.says('CENT'), 'none 1', '0.01 still owed: the reminder comes');
do $$ begin perform pg_temp.q(format('select public.record_invoice_reminder(%L)::text', md5('CENT')::uuid)); end $$;
select is((select count(*) from public.invoice_reminders where invoice_id = md5('CENT')::uuid), 1::bigint, 'and goes out by hand');

-- a payment of an order is held for that order
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
values (pg_temp.u(904), pg_temp.u(101), 'payment', 'created', pg_temp.u(201), pg_temp.u(223), '{"amount_cents": 5000, "allocation_mode": "explicit"}', 'pending', null);
set local session_replication_role = replica;
update public.events set status = 'confirmed', decided_at = now() where id = pg_temp.u(904);
set local session_replication_role = origin;
insert into public.customer_orders (id, workspace_id, subject_member_id, reference, status) values (pg_temp.u(905), pg_temp.u(101), pg_temp.u(223), 'SO-1', 'confirmed');
insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id) values (pg_temp.u(101), pg_temp.u(905), pg_temp.u(904), gen_random_uuid());
do $$ begin perform pg_temp.bill(223, 'DEPOSIT'); perform pg_temp.pays(223, 5000, pg_temp.u(904)); end $$;
select is(pg_temp.says('DEPOSIT'), 'none 1', 'a deposit of 50.00 held for an order pays no other invoice: the reminder comes');
set local session_replication_role = replica;
update public.customer_orders set status = 'cancelled', cancelled_at = now() where id = pg_temp.u(905);
set local session_replication_role = origin;
select is(pg_temp.says('DEPOSIT'), 'in_credit none', 'once the order is cancelled the money is theirs again');

-- money that waits for a decision
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
do $$ begin
  perform pg_temp.bill(224, 'WAITS');
  perform pg_temp.bill(225, 'BIG'); perform pg_temp.bill(225, 'BESIDE');
end $$;
select is(pg_temp.q(format('select public.match_invoice(%L, %L, ''exact'', '''', 5000)::text', md5('WAITS')::uuid, pg_temp.pays(224, 5000))), '', 'a payment of 50.00 waits for its approval');
select is(pg_temp.says('WAITS'), 'pending_payment none', 'the hold of the waiting payment stays, and is the reason');
select is(pg_temp.q(format('select public.match_invoice(%L, %L, ''over_credit_note'', '''', 15000)::text', md5('BIG')::uuid, pg_temp.pays(225, 15000))), '', '150.00 for an invoice of 50.00 waits too');
select is((select sum(amount_cents) from public.customer_statement_items(pg_temp.u(101), pg_temp.u(225), now() + interval '1 minute')), 0::numeric, 'its rest of 100.00 covers, on paper, the two invoices');
select is(pg_temp.says('BESIDE'), 'none 1', 'but is no credit before the payment is approved: the reminder for the other invoice comes');
select is(pg_temp.says('BIG'), 'pending_payment none', 'and the one that is being paid waits');
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.respond_to_event((select event_id from public.invoice_match_payments where invoice_id = md5('BIG')::uuid), true);
  perform set_config('request.jwt.claims', '', true);
end $$;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select is(pg_temp.says('BESIDE'), 'in_credit none', 'approved, the rest of 100.00 is theirs');

-- ── which invoice holds a credit ──
select is(pg_temp.hold(210) || ', ' || pg_temp.hold(207) || ', ' || pg_temp.hold(205), 'full 0, usage -20000, free', 'by the entry on the line, by its wording, or not at all');
select is((select l ->> 'credit_id' from public.invoices i, jsonb_array_elements(i.lines) l where i.member_id = pg_temp.u(210) and l ->> 'kind' = 'payment'), pg_temp.led(210)::text, 'a new line names its entry');
select ok(not exists (select 1 from public.invoices i, jsonb_array_elements(i.lines) l where i.member_id = pg_temp.u(207) and l ? 'credit_id'), 'an older one does not');
select is((select string_agg(public.verify_invoice_signature(i.id), ' ' order by i.member_id) from (select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true)) c,
             public.invoices i where i.member_id in (pg_temp.u(207), pg_temp.u(210)) and i.kind <> 'subscription'), 'verified verified', 'and both are verified by their signature');
do $$ begin
  set local session_replication_role = replica;
  update public.ledger_entries set description = 'Another wording' where id = pg_temp.led(207);
  set local session_replication_role = origin;
end $$;
select is((select i.kind from public.invoices i where i.id = public.credit_held_by((select id from public.ledger_entries where member_id = pg_temp.u(207) and kind = 'credit'))), 'usage',
  'an older line whose wording names no entry counts the credit as used up');
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, description, amount_cents, period, created_at)
values (pg_temp.u(901), pg_temp.u(101), pg_temp.u(207), 'credit', 'payment', 'Transfer', 20000, pg_temp.month(), now() - interval '1 hour');
select is((select string_agg(coalesce((select i.kind from public.invoices i where i.id = public.credit_held_by(le.id)), 'free'), ' ' order by le.description)
             from public.ledger_entries le where le.member_id = pg_temp.u(207) and le.kind = 'credit'), 'free usage', 'and one that names another entry does not');
set local session_replication_role = replica;
update public.invoices set voided_at = now() where member_id = pg_temp.u(210);
set local session_replication_role = origin;
select is(pg_temp.hold(210), 'free', 'an invoice cancelled gives its credit back');

-- ── a credit is assigned, moved and paid back ──
select is(pg_temp.match(205, 'exact', 5000) || '|' || pg_temp.figs(205, 'left') || '|' || pg_temp.figs(205, 'account'), '|15000|credit 15000 open 0 refund 0 net 15000', 'P pays the invoice with 50.00 of it');
select is(pg_temp.match(206, 'exact', 5000) || '|' || pg_temp.figs(206, 'account'), '|credit 0 open 0 refund 0 net 0', 'Q pays it whole');
select is(pg_temp.match(203, 'exact', 5000) || ' ' || pg_temp.match(204, 'exact', 5000), 'ERR DKB02 ERR DKB02', 'an expense pays no invoice');
select is(pg_temp.trymove(208), 'MOVED -5000', 'a payment no invoice holds goes to another member, and the invoice is open again');
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(211), 'charge', 'service', 'Coffee', 300, pg_temp.month(), 20);
select ok(pg_temp.issue(1, 211, 'full') not like 'ERR%', 'the month of the receiver is invoiced');
select is(pg_temp.trymove(208), 'this month is already invoiced to the receiving member: correct that invoice first', 'then it stays where it is');

-- an expense from its purchase on: 30.00 of 87.50 is paid back
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
values (pg_temp.u(902), pg_temp.u(101), 'expense', 'submitted', pg_temp.u(212), pg_temp.u(212), '{"amount_cents": 8750, "category": "travel", "note": "Train ticket home"}', 'confirmed', now() - interval '2 hours');
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, event_id, created_at)
values (pg_temp.u(101), pg_temp.u(212), 'credit', 'expense', 'Train ticket home', 8750, pg_temp.month(), pg_temp.u(902), now() - interval '1 hour');
create temp table claim as select o.* from public.purchase_obligations o where o.workspace_id = pg_temp.u(101) and o.creditor_member_id = pg_temp.u(212);
select is((select count(*) from claim where legacy_member_credit_id is not null), 1::bigint, 'an expense of its own purchase');
select is(pg_temp.q(format('select public.record_member_reimbursement_v1(%L, %L, 3000, %s, gen_random_uuid(), %L) is not null', pg_temp.u(101), (select id from claim), (select revision from claim), public.workspace_today(pg_temp.u(101)))),
  'true', '30.00 of it is paid back');
select is(public.payment_left_cents((select legacy_member_credit_id from claim)), 5750::bigint, 'so 57.50 is left of it');
-- what is to be paid back to people, as the business reads it: who, how much is left, and nothing once it is settled
create function pg_temp.to_pay_back(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format($q$
    select coalesce(string_agg(right(r #>> '{obligation,creditor_id}', 3) || ' ' || (r #>> '{obligation,remaining_cents}') || ' ' || (r #>> '{obligation,currency}'), ', '
                               order by (r #>> '{obligation,remaining_cents}')::int desc), 'none')
           || ' of ' || coalesce((select s ->> 'remaining_cents' || ' in ' || (s ->> 'obligations') from jsonb_array_elements(public.member_reimbursements_summary_v1(%1$L) -> 'rows') s), 'none')
      from jsonb_array_elements(public.member_reimbursements_page_v1(%1$L) -> 'rows') r where (r #>> '{obligation,remaining_cents}')::int > 0$q$, pg_temp.u(101))) $f$;
select is(pg_temp.to_pay_back(1), '212 5750 EUR of 5750 in 1', 'the business reads the person and the 57.50 still to pay back');
select is(pg_temp.to_pay_back(5), 'ERR 42501', 'another member does not');
select is(pg_temp.run_as(12, format($q$select string_agg((r #>> '{obligation,mine}') || ' ' || (r #>> '{obligation,remaining_cents}'), ',')
    from jsonb_array_elements(public.purchase_payables_page_v1(%L, 'member', 100) -> 'rows') r$q$, pg_temp.u(101))), 'true 5750', 'the person reads what is left of their own expense');
select is(pg_temp.run_as(12, format($q$select string_agg(concat_ws(' ', c ->> 'category', c ->> 'description', c ->> 'left_cents'), ',')
    from jsonb_array_elements(public.customer_statement_v1(%L, %L, %L) #> '{currencies,0,credits}') c$q$, pg_temp.u(101), pg_temp.u(212), public.workspace_today(pg_temp.u(101)))),
  'expense Train ticket home 5750', 'and reads it on their statement');
select is((select amount_cents from public.customer_statement_items(pg_temp.u(101), pg_temp.u(212), now() + interval '1 minute') where item_id = (select legacy_member_credit_id from claim)), -5750::bigint, 'and the customer statement says so');
select is(pg_temp.figs(212, 'account'), 'credit 5750 open 0 refund 0 net 5750', 'as does the account');
select is(public.period_check_receivables(pg_temp.u(101), (select min(site_id::text)::uuid from public.invoices where workspace_id = pg_temp.u(101)), now() - interval '1 day', now() + interval '1 day') #>> '{currencies,0,unspent,movements,refunded}',
  '-3000', 'the check of the period names what was paid back');

-- ── reminders ──
select is(pg_temp.state(203) ->> 'hold' || ' ' || coalesce(pg_temp.state(203) ->> 'level_due', 'none'), 'in_credit none', 'nobody is reminded while an expense leaves their account in favour');
select is(pg_temp.state(208) ->> 'hold', 'in_credit', 'nor while a payment does');
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(203), 'charge', 'service', 'Course', 3760, pg_temp.month(), 20);
select ok(pg_temp.try(203, 'usage'), 'another invoice of 37.60 uses the rest and leaves 0.10 to pay');
select is(coalesce(pg_temp.state(203) ->> 'hold', 'none') || ' ' || (pg_temp.state(203) ->> 'level_due'), 'none 1', 'then the reminder comes as before');

-- ── who may read it ──
select is(pg_temp.run_as(5, format('select public.member_account(%L)::text', pg_temp.u(203))), 'ERR DKN01', 'another member does not read the account');
select ok(not has_function_privilege('authenticated', 'public.credit_held_by(uuid, timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.purchase_credit_paid(uuid, timestamptz)', 'execute')
          and not has_function_privilege('authenticated', 'public.customer_owes_nothing(uuid, timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.credit_held_by(uuid, timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.purchase_credit_paid(uuid, timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.customer_owes_nothing(uuid, timestamptz)', 'execute'), 'and nobody calls the three new functions from outside');
select is((select string_agg(x ->> 'what' || ' ' || (x ->> 'amount_cents'), ', ' order by x ->> 'what', x ->> 'amount_cents') from (select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true)) c,
  lateral (select * from public.customer_statement_moves(pg_temp.u(101), pg_temp.u(212), jsonb_build_object('a', jsonb_build_object('kind', 'credit', 'item_id', (select legacy_member_credit_id from claim), 'currency', 'EUR', 'amount_cents', -8750)),
    jsonb_build_object('a', jsonb_build_object('kind', 'credit', 'item_id', (select legacy_member_credit_id from claim), 'currency', 'EUR', 'amount_cents', -5750)),
    (select max(coalesce(happened_at, created_datetime)) from public.purchase_settlement_allocations where workspace_id = pg_temp.u(101)), 'Europe/Paris') s) m, jsonb_array_elements(m.s) x), 'refunded 3000', 'and its statement over a period calls it paid back');
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
values (pg_temp.u(903), pg_temp.u(101), 'expense', 'submitted', pg_temp.u(212), pg_temp.u(212), '{"amount_cents": 1000, "category": "travel", "note": "Bus"}', 'confirmed', now());
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, event_id)
values (pg_temp.u(101), pg_temp.u(212), 'credit', 'expense', 'Bus', 1000, to_char(pg_temp.first(0), 'YYYY-MM'), pg_temp.u(903));
select is(pg_temp.figs(212, 'account'), 'credit 5750 open 0 refund 0 net 5750', 'an expense of the month that runs waits, as a payment does');
insert into public.ledger_entries (workspace_id, member_id, kind, category, description, amount_cents, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(212), 'charge', 'service', 'Locker', 2000, pg_temp.month(), 20);
select ok(pg_temp.issue(1, 212, 'full') not like 'ERR%', 'a month with an expense paid back in part is invoiced');
select is(pg_temp.standing(212), 'full 2000 Person 1', 'without the rest of the expense');
select is(pg_temp.to_pay_back(1), '212 5750 EUR, 212 1000 EUR of 6750 in 2', 'so it is still to be paid back, as is the one of this month');
select is((select string_agg(pg_temp.q(format('select public.record_member_reimbursement_v1(%L, %L, %s, %s, gen_random_uuid(), %L) is not null', o.workspace_id, o.id,
                                              public.payment_left_cents(o.legacy_member_credit_id), o.revision, public.workspace_today(o.workspace_id))), ',')
             from public.purchase_obligations o where o.workspace_id = pg_temp.u(101) and o.creditor_member_id = pg_temp.u(212)), 'true,true', 'both are paid back whole');
select is(pg_temp.to_pay_back(1), 'none of 0 in 0', 'and nothing is left to pay back');

-- ── what leaves the business names no entry of the account ──
select ok((select bool_and(public.linked_invoice_lines(i)::text not like '%credit_id%') and bool_or(i.lines::text like '%credit_id%')
             from public.invoices i where i.workspace_id = pg_temp.u(101)), 'the lines sent to the customer''s own business leave it out');
select * from finish();
rollback;
