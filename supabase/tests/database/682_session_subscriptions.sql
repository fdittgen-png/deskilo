-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3633 (1079, studio S4.B3): the explicit monthly studio subscription. Opened for a person by whoever issues invoices, it
-- bills the month it is in once (a second run bills nothing), its entitlement valid for that month and waiting for its
-- invoice to be settled, then active with the month's own dates; a pause or a cancel is dated, refused at a revision that
-- moved, and answered again the same; a pass is never a monthly subscription; a member opens none. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003635' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3635-' || n || '@example.test',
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


create function pg_temp.open_(p_user int, p_req int, p_holder int, p_product int, p_policy text default 'settled',
                              p_reason text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_subscription_open_v1(%L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(p_product), public.workspace_today(pg_temp.u(101)),
    p_policy, p_reason))
$f$;
create function pg_temp.change(p_req int, p_sub text, p_rev int, p_action text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, %s, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_sub, p_rev, p_action, public.workspace_today(pg_temp.u(101))))
$f$;
create function pg_temp.bill() returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_subscriptions_bill_due(%L)::text', pg_temp.u(101)))
$f$;
grant execute on all functions in schema pg_temp to authenticated;
-- only the month a subscription is in is due: no advance window
update public.workspaces set billing_rules = coalesce(billing_rules, '{}'::jsonb) || '{"subscription_advance_days": 0}'
 where id = pg_temp.u(101);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days, price_minor, currency)
values (pg_temp.u(903), pg_temp.u(101), 'membership', 'Deux cours par semaine', null, 'week', 2, null, 5900, 'EUR');

select is(pg_temp.open_(2, 2001, 203, 903), 'ERR DKN01', 'a member who issues no invoice opens no subscription');
select is(pg_temp.open_(1, 2002, 203, 901), 'ERR DKO07 {"reason": "not_a_membership"}', 'a pass is never a monthly subscription');
select set_config('t.s', pg_temp.open_(1, 2003, 203, 903), false);
select is(pg_temp.f(current_setting('t.s'), 'state'), 'active', 'opened for the customer');
select is(pg_temp.f(pg_temp.open_(1, 2003, 203, 903), 'replayed'), 'true', 'asked again, the same subscription');

-- ── the month it is in, billed once ──
select is(pg_temp.bill(), '1', 'the month it is in is billed');
select is(pg_temp.bill(), '0', 'a second run bills nothing');
select is((select count(*)::int from public.session_subscription_periods where subscription_id = pg_temp.f(current_setting('t.s'), 'subscription_id')::uuid),
  1, 'one billed month');
select set_config('t.p', (select p.invoice_id::text || ',' || p.entitlement_id::text from public.session_subscription_periods p
                           where p.subscription_id = pg_temp.f(current_setting('t.s'), 'subscription_id')::uuid), false);
select is((select e.state || ' ' || (e.valid_from = date_trunc('month', public.workspace_today(pg_temp.u(101)))::date)::text
                  || ' ' || (e.valid_until = (date_trunc('month', public.workspace_today(pg_temp.u(101))) + interval '1 month - 1 day')::date)::text
             from public.session_entitlements e where e.id = split_part(current_setting('t.p'), ',', 2)::uuid),
  'pending true true', 'its month waits for the invoice, from the first to the last day');
select is((select i.lines #>> '{0,commercial,sells}' from public.invoices i where i.id = split_part(current_setting('t.p'), ',', 1)::uuid),
  'service', 'a subscription to classes is a service');
select pg_temp.match(split_part(current_setting('t.p'), ',', 1), 5900);
select is((select e.state || ' ' || (e.valid_from = date_trunc('month', public.workspace_today(pg_temp.u(101)))::date)::text
             from public.session_entitlements e where e.id = split_part(current_setting('t.p'), ',', 2)::uuid),
  'active true', 'settled: active, still for its own month');
select is((select total_cents from public.invoices where id = split_part(current_setting('t.p'), ',', 1)::uuid), 5900,
  'the month is billed at the price it was opened at');

-- ── a dated change ──
select is(pg_temp.change(2101, pg_temp.f(current_setting('t.s'), 'subscription_id'), 7, 'pause'),
  'ERR DKO11 {"reason": "revision", "revision": 1}', 'a change at a revision that moved is refused');
select is(pg_temp.f(pg_temp.change(2102, pg_temp.f(current_setting('t.s'), 'subscription_id'), 1, 'cancel'), 'state'), 'cancelled',
  'cancelled from today');
select is(pg_temp.f(pg_temp.change(2102, pg_temp.f(current_setting('t.s'), 'subscription_id'), 1, 'cancel'), 'replayed'), 'true',
  'asked again: the same dated outcome');
select is((select count(*)::int from public.session_entitlements where id = split_part(current_setting('t.p'), ',', 2)::uuid and state = 'active'),
  1, 'the month billed stays as it is');

-- ── what they hold, in their data export ──
select is(pg_temp.run_as(3, format('select (select count(*) from jsonb_array_elements(public.export_my_data(%L) -> ''session_entitlements''))::text', pg_temp.u(101))),
          (select count(*)::text from public.session_entitlements where member_id = pg_temp.u(203)),
          'a person exports what they hold');
select is(pg_temp.run_as(3, format('select (public.export_my_data(%L) -> ''session_subscriptions'' -> 0 ->> ''state'') || '' '' || jsonb_array_length(public.export_my_data(%L) -> ''session_subscription_periods'') || '' '' || jsonb_array_length(public.export_my_data(%L) -> ''session_subscription_changes'')', pg_temp.u(101), pg_temp.u(101), pg_temp.u(101))),
          'cancelled 1 1', 'their subscription, its billed month and its dated cancellation');
-- #4718: the export also holds the person's own share, mirrored as half-days; the sessions are the studio's
select is(pg_temp.run_as(2, format('select jsonb_array_length(jsonb_path_query_array(public.export_my_data(%L) -> ''session_entitlements'', ''$[*] ? (@.unit == "session")'')) + jsonb_array_length(public.export_my_data(%L) -> ''session_subscriptions'')', pg_temp.u(101), pg_temp.u(101))),
          '0', 'never another person''s');
select * from finish();
rollback;
