-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a business connects again after a move, what its first run will do, and a payment that still reaches the server it left. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8514-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the reason
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name
$f$;
-- what person n reads, and one line of it as "had/now"
create or replace function pg_temp.reads(n int, p_shop text, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_connections_v1(%L)::text', pg_temp.shop(p_shop)), p_aal)
$f$;
create or replace function pg_temp.lines(n int, p_shop text) returns text language sql as $f$
  select string_agg(concat_ws(' ', c ->> 'kind', nullif(c ->> 'name', ''), (c ->> 'had') || coalesce('/' || (c ->> 'now'), '')), ', ' order by o)
    from jsonb_array_elements(pg_temp.reads(n, p_shop)::jsonb -> 'connections') with ordinality x(c, o)
$f$;

-- 3 owns the shop that leaves, 7 the one that came, 5 is an administrator of both and owns neither
do $$
declare r text; p text[];
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'anew-' || n || '@test.example', '', now(), now(), now()
    from unnest(array[3, 5, 7]) n;
  foreach p slice 1 in array array[['3', 'Leaving shop', '32'], ['7', 'Came shop', '34']] loop
    r := pg_temp.as_user(p[1]::int, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(p[3]::int), p[2]));
    if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  end loop;
  insert into public.members (workspace_id, user_id, status, is_admin)
  select pg_temp.shop(s), pg_temp.u(5), 'active', true from unnest(array['Leaving shop', 'Came shop']) s;
end $$;
insert into public.payment_credentials (workspace_id, provider, config) values (pg_temp.shop('Leaving shop'), 'stripe', '{"secret_key": "fixture-hidden"}');
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency)
select pg_temp.shop('Leaving shop'), (select id from public.members where workspace_id = pg_temp.shop('Leaving shop') and is_owner), 'stripe', o, '2026-12', 1200, 'EUR'
  from unnest(array['cs_open', 'cs_back', 'pending:x']) o;

-- ── the list on the old server ──
select is(pg_temp.lines(3, 'Leaving shop'), 'payments stripe 1', 'the old server says what will have to be connected, and nothing of a till the business never had');
select ok(pg_temp.reads(3, 'Leaving shop') !~ 'fixture|hidden', 'no part of a key is in it');
select is(pg_temp.reads(5, 'Leaving shop'), 'ERR DKR27 not_owner', 'an administrator who is no owner does not read the list there');
select is(pg_temp.reads(5, 'Came shop'), 'ERR DKR27 not_owner', 'nor on the new server');
select is(pg_temp.reads(3, 'Leaving shop', 'aal1'), 'ERR DKR27 second_factor', 'the owner gives the second factor');

-- ── a payment that arrives late ──
create or replace function pg_temp.note(p_number text, p_kind text, p_intent uuid default null) returns boolean language sql as $f$
  select public.payment_late_note_v1('stripe', p_number, p_kind, p_intent)
$f$;
select is(pg_temp.note('cs_open', 'payment'), false, 'a business that works books its payments itself');
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.shop('Leaving shop'), 'moving_away');
-- one transaction remembers that no business rested; each call of a provider is a transaction of its own
select set_config('deskilo.at_rest', '', true);
select is(pg_temp.note('cs_open', 'payment'), false, 'before the release the notice is not taken');
select throws_ok($$select public.settle_online_payment('stripe', 'cs_open', 'pi_1', 1200)$$, 'DKR24', null, 'and booking it is refused, so the provider comes again');
select is((select count(*)::int from public.business_late_payments), 0, 'nothing is kept yet');
update public.businesses_at_rest set reason = 'moved_away' where workspace_id = pg_temp.shop('Leaving shop');
select is(array[pg_temp.note('cs_open', 'payment'), pg_temp.note('cs_open', 'payment'), pg_temp.note('cs_open', 'payment')], '{t,t,t}', 'after it the notice is taken, each of the three times');
select is(pg_temp.note('cs_back', 'refund'), true, 'a refund too');
select is(pg_temp.note('cs_gone', 'none', (select id from public.payment_intents where order_id = 'cs_back')), true, 'a payment that ended without money is taken and not kept');
select is(pg_temp.note('cs_late', 'payment', (select id from public.payment_intents where order_id = 'pending:x')), true, 'a payment whose number came too late as well');
select is(pg_temp.note('cs_nobody', 'payment'), false, 'a number nobody has is not ours');
select is((select string_agg(l ->> 'number' || ' ' || (l ->> 'kind') || ' ' || (l ->> 'by_itself'), ', ' order by l ->> 'number')
             from jsonb_array_elements(pg_temp.reads(3, 'Leaving shop')::jsonb -> 'late') l),
  'cs_back refund false, cs_late payment false, cs_open payment true', 'the owner reads each once: what the new server books and what is compared by hand');
select is((select count(*)::int from public.payment_intents where order_id = 'cs_open' and status = 'created'), 1, 'and nothing was booked here');
select is((select string_agg(r || ' ' || p, ', ') from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['select', 'insert', 'update', 'delete']) p
            where has_table_privilege(r, 'public.business_late_payments', p)), null, 'nobody reads or writes the table itself');
update public.businesses_at_rest set reason = 'other' where workspace_id = pg_temp.shop('Leaving shop');
select is(jsonb_array_length(pg_temp.reads(3, 'Leaving shop')::jsonb -> 'late'), 2, 'handed back, it asks for its open payments itself: only what is compared by hand stays');

-- ── the list on the new server ──
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint, connections)
values (pg_temp.u(41), pg_temp.shop('Came shop'), pg_temp.u(80), repeat('a', 64),
        '[{"kind": "payments", "name": "stripe", "count": 1}, {"kind": "boards", "name": "", "count": 2}]');
select is(pg_temp.lines(7, 'Came shop'), 'payments stripe 1/0, boards 2/0', 'both wait');
insert into public.payment_credentials (workspace_id, provider) values (pg_temp.shop('Came shop'), 'stripe');
insert into public.kiosk_devices (workspace_id, name, secret_hash) values (pg_temp.shop('Came shop'), 'Door', repeat('b', 64));
select is(pg_temp.lines(7, 'Came shop'), 'payments stripe 1/1, boards 2/1', 'the account is connected again by its own row, without a press; one of two boards');
select is(pg_temp.reads(7, 'Came shop')::jsonb -> 'first_run', 'null'::jsonb, 'a business that works has no first run ahead');

-- ── a payment that was open when the business left is booked here, once ──
insert into public.payment_intents (workspace_id, member_id, provider, order_id, period, amount_cents, currency, created_at)
select id, (select m.id from public.members m where m.workspace_id = w.id and m.is_owner), 'stripe', 'cs_open_here', '2026-12', 1200, 'EUR', now() - interval '2 days'
  from public.workspaces w where w.id = pg_temp.shop('Came shop');
select is((select string_agg(i ->> 'order_id', ', ') from public.payment_reconciliation_claim_v1(600, public.payment_reconciliation_begin_v1(), 50) c,
             jsonb_array_elements(c.intents) i where c.workspace_id = pg_temp.shop('Came shop')), 'cs_open_here', 'the new server asks the provider for the open payment');
select public.settle_online_payment('stripe', 'cs_open_here', 'pi_9', 1200);
select public.settle_online_payment('stripe', 'cs_open_here', 'pi_9', 1200);
select is((select status || ' ' || (select count(*) from public.ledger_entries l where l.workspace_id = i.workspace_id and l.amount_cents = 1200)
             from public.payment_intents i where order_id = 'cs_open_here'), 'captured 1', 'and books it exactly once');

-- ── the first run: what is counted is what the jobs then make ──
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"scheduledExpenses": true, "invoicing": true, "subscriptionInvoices": true}',
       created_at = now() - interval '70 days', street = '1 Synthetic Street', city = 'Capital', postal_code = '1000', vat_regime = 'vat_registered',
       vat_id = 'FR123456789', legal_id = 'REG-FR', vat_regime_confirmed_at = now() where id = pg_temp.shop('Came shop');
update public.members set subscription_pct = 100, joined_at = now() - interval '70 days' where workspace_id = pg_temp.shop('Came shop') and is_owner;
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.shop('Came shop'), 'Synthetic standard', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.shop('Came shop');
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.shop('Came shop'), 0, 100, 4000, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Person', country_code = 'FR', street = '2 Synthetic Street', city = 'Capital',
       postal_code = '1000', legal_id = 'REG-CUSTOMER' where id in (pg_temp.u(5), pg_temp.u(7));
insert into public.expense_schedules (workspace_id, member_id, title, amount_cents, starts_on, unit, every, status, next_due)
select pg_temp.shop('Came shop'), (select id from public.members where workspace_id = pg_temp.shop('Came shop') and is_owner), 'Rent', 100, d, 'day', 7, 'active', d
  from (select public.workspace_today(pg_temp.shop('Came shop')) - 15 as d) x;
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.shop('Came shop'), 'arrived');
create temp table said as select pg_temp.reads(7, 'Came shop')::jsonb -> 'first_run' as run;
select isnt((select run ->> 'invoices' from said), '0', 'an invoice is due');
select is((select run ->> 'entries' from said), '3', 'three weekly entries are due');
delete from public.businesses_at_rest where workspace_id = pg_temp.shop('Came shop');
select set_config('deskilo.at_rest', '', true);
select is(public.sweep_expense_schedules(null), (select (run ->> 'entries')::int from said), 'and the job makes as many');
select is(public.sweep_billing_invoices(null), (select (run ->> 'invoices')::int from said), 'the invoices as many as were said');
select is((select provolatile::text from pg_proc where oid = 'public.business_first_run(uuid)'::regprocedure), 's', 'counting can write nothing');
select * from finish();
rollback;
