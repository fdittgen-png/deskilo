-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4574 (1058): a weighed item sold by price. The amount asked gives the exact weight at the item's price -- the fewest
-- decimals whose line comes to it, in a currency of 0, 2 or 3 decimals -- the line holds that quantity and the amount
-- asked, and the quantity a body sends is never the word; an amount not above zero, or one asked of an item not weighed
-- or at another price, is refused in words; an item weighed by its group is sold by price too. Rolled back.
begin;
select plan(14);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create or replace function pg_temp.draft(p_req int, p_item int, p_extra text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), format('{"lines": [{"item_id": "%s", "quantity": "1"%s}]}', pg_temp.u(p_item), p_extra)))
$f$;
create or replace function pg_temp.line(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> array['lines', '0', 'commercial', k] else p end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tweigh-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Weighed by price FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.item_groups (id, workspace_id, name, sold_by_weight) values
  (pg_temp.u(501), pg_temp.u(101), 'Olives', true);
insert into public.services (id, workspace_id, name, price_cents, active, sold_by_weight, group_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Comte', 2400, true, true, null),
  (pg_temp.u(302), pg_temp.u(101), 'Croissant', 120, true, null, null),
  (pg_temp.u(303), pg_temp.u(101), 'Green olives', 1800, true, null, pg_temp.u(501));

-- the one computation: the fewest decimals whose line comes to the amount asked
select is(public.counter_quantity_for_amount(2400, 500), '0.2083', '5.00 of a 24.00 cheese is 0.2083 kg, whose line is 5.00');
select is(public.counter_quantity_for_amount(210, 420), '2', 'a whole quantity when the amount is a multiple');
select is(public.counter_quantity_for_amount(3000, 1000), '0.3333', 'a currency without decimals: 1000 of a 3000 item');
select is(public.counter_quantity_for_amount(4500, 1000), '0.2222', 'a currency of three decimals: 1.000 of a 4.500 item');
select is(public.counter_quantity_for_amount(2400, 0), null, 'nothing asked is no quantity');

-- the draft takes the quantity the amount gives, never the body's
select set_config('t.d', pg_temp.draft(901, 301, ', "asked_minor": "500"'), false);
select is(pg_temp.line(current_setting('t.d'), 'quantity'), '0.2083', 'the line holds the exact weight the amount gives');
select is(current_setting('t.d')::jsonb #>> '{totals,gross_minor}', '500', 'and comes to the amount asked');
select is((select l.frozen #>> '{input,asked_minor}' from public.counter_receipt_lines l
            where l.receipt_id = (current_setting('t.d')::jsonb ->> 'receipt_id')::uuid), '500', 'the line keeps the amount asked');
select is(pg_temp.line(pg_temp.draft(902, 303, ', "asked_minor": "900"'), 'quantity'), '0.5', 'an item weighed by its group is sold by price too');

-- refused in words
select is(pg_temp.draft(903, 301, ', "asked_minor": "0"'), 'ERR DKL02 {"reason": "asked_amount"}', 'nothing asked is refused');
select is(pg_temp.draft(904, 301, ', "asked_minor": "-500"'), 'ERR DKL02 {"reason": "asked_amount"}', 'a negative amount is refused');
select is(pg_temp.draft(905, 302, ', "asked_minor": "500"'), 'ERR DKL02 {"reason": "asked_item"}', 'an item not weighed is not sold by price');
select is(pg_temp.draft(906, 301, ', "asked_minor": "500", "discount_percent": "5"'), 'ERR DKL02 {"reason": "asked_item"}',
          'a weighed item is sold by price at its own price only');
select is((select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(101)), 2, 'the refusals drafted nothing');

select * from finish();
rollback;
