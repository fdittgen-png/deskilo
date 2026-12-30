-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1531: a business on a chosen date beside its linked partner in real time, in one transaction; and the time of a business in a view,
-- in a policy and in a call that may only read. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15250000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what person n gets from a call, or the code of its refusal
create function pg_temp.as_(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin execute p_sql into v;
  exception when others then v := 'ERR ' || sqlstate; end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'beside-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id, environment, feature_flags)
select pg_temp.u(100 + n), 'Synthetic ' || n, 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(n), 'vat_registered', 'DE' || (123456788 + n), 'dev',
       '{"systemDate": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "supplyExpenses": true, "purchases": true}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, status) values (pg_temp.u(301), pg_temp.u(101), 'customer');
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier) values (pg_temp.u(402), pg_temp.u(102), '1', 'Synthetic 1', 'DE123456789', 'DE123456789');
insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
values (pg_temp.u(101), pg_temp.u(301), pg_temp.u(102), 'confirmed', gen_random_uuid(), pg_temp.u(201), now());
insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
values (pg_temp.u(102), 'supplier', pg_temp.u(402), pg_temp.u(101), 'confirmed', gen_random_uuid(), pg_temp.u(202), now());

-- ── the seller stands on a day of its own, the buyer in real time ──
select is(pg_temp.as_(1, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2026-01-31T16:30'', 0) x', pg_temp.u(101))), 'ok', 'the seller chooses the last of January');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, period, kind, issued_at, due_on, vat_totals, parties, source, service_date)
values (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(201), 'S-1', 't', '[{"kind": "service", "label": "A", "quantity": 1, "amount_cents": 12000, "vat_percent": 20}]', 12000, 'EUR', 'Synthetic 2', 'Synthetic 1', 'O', 'sig', null, 'full',
        public.business_now(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 14, '[{"percent": 20, "net_cents": 10000, "vat_cents": 2000, "gross_cents": 12000}]', '{"seller": {"name": "Synthetic 1", "vat_id": "DE123456789"}}', 'standalone', public.workspace_today(pg_temp.u(101)));
select is(pg_temp.as_(1, format('select x ->> ''state'' from public.deliver_linked_invoice_v1(%L, gen_random_uuid()) x', pg_temp.u(501))), 'delivered', 'its invoice goes over to the linked buyer');
select is((select issue_date::text from public.einvoice_inbox where workspace_id = pg_temp.u(102)), '2026-01-31', 'and arrives with the date the seller gave it');
select is(public.business_now(pg_temp.u(102)), now(), 'the buyer has real time in the same transaction');
select is(public.workspace_today(pg_temp.u(102)), (now() at time zone 'Europe/Berlin')::date, 'and the real day');
select is(public.workspace_today(pg_temp.u(101))::text, '2026-01-31', 'the seller still its own');
select is((select count(*)::int from public.workspace_clocks where workspace_id = pg_temp.u(102)), 0, 'and the buyer has no mark of a chosen date');

-- ── a view, a policy, a call that may only read ──
create view public.zz_clock_view with (security_invoker = true) as select w.id, public.workspace_today(w.id) as day, public.business_now(w.id) as at from public.workspaces w;
create table public.zz_clock_rows (workspace_id uuid, open_on date);
alter table public.zz_clock_rows enable row level security;
-- As every policy here: a function of the app answers for whoever asks.
create function public.zz_is_open(p_workspace_id uuid, p_day date) returns boolean language sql stable security definer set search_path to 'public' as $f$ select p_day <= public.business_now(p_workspace_id)::date $f$;
grant execute on function public.zz_is_open(uuid, date) to authenticated;
create policy zz_open on public.zz_clock_rows for select to authenticated using (public.zz_is_open(workspace_id, open_on));
create policy zz_raw on public.zz_clock_rows for insert to authenticated with check (open_on <= (select public.business_now(workspace_id))::date);
grant select, insert on public.zz_clock_rows to authenticated;
insert into public.zz_clock_rows select pg_temp.u(100 + n), d from generate_series(1, 2) n, unnest(array['2026-01-31', '2026-02-01']::date[]) d;
select is((select string_agg(day || ' ' || (at = now()), ', ' order by id) from public.zz_clock_view where id in (pg_temp.u(101), pg_temp.u(102))),
  '2026-01-31 false, ' || (now() at time zone 'Europe/Berlin')::date || ' true', 'in a view each row has the time of its business');
select set_config('deskilo.clock', '', true);
select is(pg_temp.as_(1, 'select string_agg(right(workspace_id::text, 3) || '' '' || open_on, '', '' order by workspace_id, open_on) from public.zz_clock_rows'),
  '101 2026-01-31, 102 2026-01-31, 102 2026-02-01', 'in a policy too: what is of tomorrow for the one is of the past for the other');
select is(pg_temp.as_(1, format('insert into public.zz_clock_rows values (%L, ''2026-01-31'') returning ''in''', pg_temp.u(101))), 'ERR 42501',
  'business_now by itself is for the functions of the app: a policy that names it lets nobody in');
savepoint only_read;
select set_config('deskilo.clock', '', true);
set local transaction_read_only = on;
select is(to_char(public.business_now(pg_temp.u(101)) at time zone 'Europe/Berlin', 'YYYY-MM-DD HH24:MI') || ' ' || current_setting('transaction_read_only'), '2026-01-31 16:30 on', 'a call that may only read gets the chosen moment');
rollback to savepoint only_read;

-- ── what the two at once must never reach, one after the other ──
select throws_ok(format('update public.workspaces set environment = ''prod'' where id = %L', pg_temp.u(101)), 'DKT02', null, 'a business with a date does not become real');
select lives_ok(format('update public.workspaces set environment = ''prod'' where id = %L', pg_temp.u(102)), 'its partner without one does');
select is(pg_temp.as_(2, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2026-01-31T16:30'', 0) x', pg_temp.u(102))), 'ERR DKT02', 'and then gets none');

-- ── towards a linked real business ──
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, period, kind, issued_at, due_on, vat_totals, parties, source, service_date)
values (pg_temp.u(502), pg_temp.u(101), pg_temp.u(301), pg_temp.u(201), 'S-2', 't', '[{"kind": "service", "label": "A", "quantity": 1, "amount_cents": 12000, "vat_percent": 20}]', 12000, 'EUR', 'Synthetic 2', 'Synthetic 1', 'O', 'sig', null, 'full',
        public.business_now(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 14, '[{"percent": 20, "net_cents": 10000, "vat_cents": 2000, "gross_cents": 12000}]', '{"seller": {"name": "Synthetic 1", "vat_id": "DE123456789"}}', 'standalone', public.workspace_today(pg_temp.u(101)));
update public.workspaces set feature_flags = feature_flags || '{"interWorkspaceOrders": true, "salesOrders": true, "purchaseOrders": true}' where id in (pg_temp.u(101), pg_temp.u(102));
select is(pg_temp.as_(1, format('select concat_ws('' '', x ->> ''state'', x ->> ''reason'') from public.deliver_linked_invoice_v1(%L, gen_random_uuid()) x', pg_temp.u(502))), 'not_delivered copy', 'an invoice does not go over');
select is((select count(*)::int from public.einvoice_inbox where workspace_id = pg_temp.u(102)), 1, 'the real business has only the one from before');
select throws_ok(format('select public.interworkspace_pair(%L, %L, false)', pg_temp.u(101), pg_temp.u(102)), 'DKQ22', 'a live business and a test business exchange nothing', 'nor an order: the two may not pair');
select * from finish();
rollback;
