-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3633 (1075, studio S4.B1): selling and granting what pays for a session. A sale is one standalone invoice with one line
-- (one pass, its price, quantity 1) and one entitlement that keeps the invoice and its line; two purchases are two sales; a
-- sale asked again is the same. Sold `settled`, the entitlement waits for its invoice to be settled: issued or partly
-- paid it stays pending, a match that reaches the total activates it once. Sold on credit it is active at once, with who
-- decided and why, the invoice open. A grant is active with no invoice. A member sells and grants nothing. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003634' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.sell(p_user int, p_req int, p_holder int, p_product int, p_policy text default 'settled',
                             p_reason text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(p_product), p_policy, p_reason))
$f$;
create function pg_temp.grant_(p_user int, p_req int, p_holder int, p_product int, p_reason text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_entitlement_grant_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(p_product), p_reason))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- the invoice's match as the server keeps it: [p_cents] paid, confirmed or still waiting for its validator
create function pg_temp.match(p_invoice text, p_cents int, p_status text default 'confirmed') returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), p_invoice::uuid, p_cents, 'exact', p_status)
  on conflict (invoice_id) do update set paid_cents = excluded.paid_cents, status = excluded.status
$f$;
create function pg_temp.state_of(p_entitlement text) returns text language sql as $f$
  select state from public.session_entitlements where id = p_entitlement::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3634-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address) values
  (pg_temp.u(101), 'Studio Est', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Lena Petit', street = '1 rue X', postal_code = '75001', city = 'Paris',
       country_code = 'FR' where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Dix cours', 10, 180, 12000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'trial', 'Cours d''essai', 1, 30, 0, 'EUR');

-- ── who sells ──
select is(left(pg_temp.sell(2, 1001, 203, 901), 9), 'ERR P0001', 'a member who issues no invoice sells nothing (the invoice''s own issuer check)');
select is(pg_temp.grant_(2, 1002, 203, 902, 'welcome'), 'ERR DKN01', 'nor grants');

-- ── a sale: one invoice, one line, one entitlement that waits for the money ──
select set_config('t.s1', pg_temp.sell(1, 1101, 203, 901), false);
select is(pg_temp.f(current_setting('t.s1'), 'state'), 'pending', 'sold, the pass waits for its invoice to be settled');
select is((select (i.total_cents::text || ' ' || jsonb_array_length(i.lines)::text || ' ' || (i.lines -> 0 -> 'commercial' ->> 'quantity'))
             from public.invoices i where i.id = pg_temp.f(current_setting('t.s1'), 'invoice_id')::uuid),
          '12000 1 1', 'one invoice of one line: one pass at its price, its ten sessions are not the quantity');
select is((select i.lines #>> '{0,commercial,sells}' from public.invoices i where i.id = pg_temp.f(current_setting('t.s1'), 'invoice_id')::uuid),
          'service', 'a pass for classes is a service');
select is((select (e.source_line_id::text = (i.lines -> 0 -> 'commercial' ->> 'line_id'))::text
             from public.session_entitlements e join public.invoices i on i.id = e.source_invoice_id
            where e.id = pg_temp.f(current_setting('t.s1'), 'entitlement_id')::uuid), 'true',
          'the entitlement keeps the invoice and its line');
select is(pg_temp.f(pg_temp.sell(1, 1101, 203, 901), 'replayed'), 'true', 'asked again, the same sale');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 1, 'and still one invoice');
select set_config('t.s2', pg_temp.sell(1, 1102, 203, 901), false);
select isnt(pg_temp.f(current_setting('t.s2'), 'invoice_id'), pg_temp.f(current_setting('t.s1'), 'invoice_id'),
            'the same pass bought twice is two sales, two invoices');

-- ── settlement ──
select pg_temp.match(pg_temp.f(current_setting('t.s1'), 'invoice_id'), 5000);
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s1'), 'entitlement_id')), 'pending', 'part of the money: still pending');
select pg_temp.match(pg_temp.f(current_setting('t.s1'), 'invoice_id'), 12000, 'pending');
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s1'), 'entitlement_id')), 'pending',
          'the whole of it, but waiting for its validator: still pending');
select pg_temp.match(pg_temp.f(current_setting('t.s1'), 'invoice_id'), 12000, 'confirmed');
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s1'), 'entitlement_id')), 'active', 'the whole of it, confirmed: active');
select is((select (valid_from = public.workspace_today(pg_temp.u(101)))::text || ' ' || (valid_until - valid_from + 1)::text
             from public.session_entitlements where id = pg_temp.f(current_setting('t.s1'), 'entitlement_id')::uuid),
          'true 180', 'valid from the day it became active, for its 180 days');
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s2'), 'entitlement_id')), 'pending', 'the other sale still waits for its own invoice');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
values (pg_temp.u(101), pg_temp.f(current_setting('t.s2'), 'invoice_id')::uuid, 9000, 'under_accepted', 'confirmed');
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s2'), 'entitlement_id')), 'pending',
          'paid in part and accepted, the remainder still owed: pending');
update public.invoice_matches set writeoff_at = now() where invoice_id = pg_temp.f(current_setting('t.s2'), 'invoice_id')::uuid;
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s2'), 'entitlement_id')), 'active',
          'the remainder written off by a validated decision: settled, active');
delete from public.invoice_matches where invoice_id = pg_temp.f(current_setting('t.s1'), 'invoice_id')::uuid;
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s1'), 'entitlement_id')), 'pending',
          'the match undone: an unused pass is pending again');

-- ── on credit, and the grant ──
select is(pg_temp.sell(1, 1103, 203, 901, 'credit', ''), 'ERR DKO07 {"reason": "credit_reason"}', 'a sale on credit says why');
select set_config('t.c', pg_temp.sell(1, 1104, 203, 901, 'credit', 'pays at the end of the month'), false);
select is((select e.state || ' ' || (e.credit_by_member_id = pg_temp.u(201))::text || ' ' || e.credit_reason
             from public.session_entitlements e where e.id = pg_temp.f(current_setting('t.c'), 'entitlement_id')::uuid),
          'active true pays at the end of the month', 'on credit: active at once, with who decided and why');
select set_config('t.g', pg_temp.grant_(1, 1105, 203, 902, 'welcome class'), false);
select is((select e.state || ' ' || e.source_kind || ' ' || (e.source_invoice_id is null)::text || ' ' || e.grant_reason
             from public.session_entitlements e where e.id = pg_temp.f(current_setting('t.g'), 'entitlement_id')::uuid),
          'active grant true welcome class', 'a grant is active with no invoice, with why');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 3, 'two sales and one on credit: three invoices, none for the grant');

-- ── a sale lowered by a credit note ──
select set_config('t.s3', pg_temp.sell(1, 1106, 203, 901), false);
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on,
                             credit_of_invoice_id)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'AV-3634', 'Credit', '[]'::jsonb, -2000, 'EUR', 'Lena Petit',
        'Studio Est', 'Owner', 'sig', null, 'full', 'standalone', public.workspace_today(pg_temp.u(101)),
        public.workspace_today(pg_temp.u(101)), pg_temp.f(current_setting('t.s3'), 'invoice_id')::uuid);
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s3'), 'entitlement_id')), 'pending', 'credited 20.00 of 120.00: that alone activates nothing');
select pg_temp.match(pg_temp.f(current_setting('t.s3'), 'invoice_id'), 9999);
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s3'), 'entitlement_id')), 'pending', 'nor does a payment one cent below the 100.00 left');
select pg_temp.match(pg_temp.f(current_setting('t.s3'), 'invoice_id'), 10000);
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s3'), 'entitlement_id')), 'active', 'the 100.00 paid, the pass is active');

-- ── a sale credited in full while a part of its price waited for its validator ──
select set_config('t.s4', pg_temp.sell(1, 1107, 203, 901), false);
select pg_temp.match(pg_temp.f(current_setting('t.s4'), 'invoice_id'), 4000, 'pending');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on,
                             credit_of_invoice_id)
values (pg_temp.u(702), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'AV-3635', 'Credit', '[]'::jsonb, -12000, 'EUR', 'Lena Petit',
        'Studio Est', 'Owner', 'sig', null, 'full', 'standalone', public.workspace_today(pg_temp.u(101)),
        public.workspace_today(pg_temp.u(101)), pg_temp.f(current_setting('t.s4'), 'invoice_id')::uuid);
select pg_temp.match(pg_temp.f(current_setting('t.s4'), 'invoice_id'), 4000, 'confirmed');
select is(pg_temp.state_of(pg_temp.f(current_setting('t.s4'), 'entitlement_id')), 'revoked', 'credited in full, the pass has ended: a part approved afterwards buys none');
select is(public.invoice_settled_by_payment(pg_temp.f(current_setting('t.s4'), 'invoice_id')::uuid)::text || ' '
            || public.invoice_settled_by_payment(pg_temp.f(current_setting('t.s3'), 'invoice_id')::uuid)::text, 'false true',
          'the sale credited in part and paid is settled by its payment, this one is not');

select * from finish();
rollback;
