-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4681 (1096): an item's promotional price is charged while the business's own date is within its dates and the
-- feature is on: the till's pricing, a discount, an item's unit price and the price tag take it; before, after, with
-- the feature off or on another business's day it is the regular price. A promotion is above zero and below the regular
-- price, ends on or after it starts, and a regular price below it is refused. A correction refunds what the sale
-- charged, the promotion over or not. Rolled back.
begin;
select plan(15);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- the price the till lists an item's line at in a business
create or replace function pg_temp.lp(p_ws int, p_item int) returns text language sql as $f$
  select public.counter_line_prices(pg_temp.u(p_ws), 'till', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', '1'))) -> 0 ->> 'list_price'
$f$;
create or replace function pg_temp.promo(p_item int, p_from int, p_until int) returns void language sql as $f$
  update public.services
     set promo_from = public.workspace_today(workspace_id) + p_from, promo_until = public.workspace_today(workspace_id) + p_until
   where id = pg_temp.u(p_item)
$f$;
create or replace function pg_temp.refused(p_sql text) returns text language plpgsql as $f$
begin
  execute p_sql;
  return 'done';
exception when others then
  return sqlstate;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.secret(n int) returns text language sql immutable as $f$
  select lpad(to_hex(n), 64, '0')
$f$;
create or replace function pg_temp.sha(n int) returns text language sql immutable as $f$
  select encode(extensions.digest(decode(pg_temp.secret(n), 'hex'), 'sha256'), 'hex')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'promo-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Promotions FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "promotions": true}', '{}'),
  (pg_temp.u(102), 'No promotions', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(103), 'Promotion tags', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true, "promotions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 3) w;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
select pg_temp.u(800 + w), pg_temp.u(100 + w), 'Standard', 20, 'S', true, 'standard' from generate_series(1, 3) w;
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"'::jsonb from generate_series(1, 3) w;
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.max_discount_percent', '50'::jsonb);
insert into public.services (id, workspace_id, name, price_cents, promo_price_cents, promo_from, promo_until) values
  (pg_temp.u(301), pg_temp.u(101), 'Gift basket', 1000, 800, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 1),
  (pg_temp.u(302), pg_temp.u(102), 'Gift basket', 1000, 800, public.workspace_today(pg_temp.u(102)) - 1, public.workspace_today(pg_temp.u(102)) + 1),
  (pg_temp.u(303), pg_temp.u(103), 'Gift basket', 1000, 800, null, null);
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(103), 'Front counter', true);
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at, purpose, tag_item_id)
values (pg_temp.u(601), pg_temp.u(103), pg_temp.u(401), pg_temp.u(501), 'ideaspark_st7789_v1', 'AB12-CD34', '1.0.4', 'v1', pg_temp.sha(1), 'paired', now(), 'price_tag', pg_temp.u(303));

-- the business's own day
select pg_temp.promo(301, -1, 1);
select is(pg_temp.lp(101, 301), '8', 'while the promotion runs the till lists the item at its promotional price');
select is(pg_temp.lp(102, 302), '10', 'with the feature off it is the regular price');
select is(public.item_unit_price(pg_temp.u(101), pg_temp.u(301), null), 800::bigint, 'the item''s unit price is the promotion');
select is(public.counter_line_prices(pg_temp.u(101), 'till', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1', 'discount_percent', '10'))) -> 0 ->> 'unit_price',
  '7.2', 'a discount is taken off the promotional price');
select pg_temp.promo(301, 1, 2);
select is(pg_temp.lp(101, 301), '10', 'before the promotion starts it is the regular price');
select pg_temp.promo(301, -2, -1);
select is(pg_temp.lp(101, 301), '10', 'after it ends it is the regular price');
-- the promotion is the business's own day: UTC+14 and UTC-12 never share a date
update public.workspaces set timezone = 'Etc/GMT-14' where id = pg_temp.u(101);
select pg_temp.promo(301, 0, 0);
select is(pg_temp.lp(101, 301), '8', 'a one-day promotion runs on the business''s own date');
update public.workspaces set timezone = 'Etc/GMT+12' where id = pg_temp.u(101);
select is(pg_temp.lp(101, 301), '10', 'and not on a date the business is not at');
update public.workspaces set timezone = 'Europe/Paris' where id = pg_temp.u(101);

-- what a promotion may be
select is(pg_temp.refused(format('update public.services set promo_price_cents = 1000 where id = %L', pg_temp.u(301))), '23514',
  'a promotion at the regular price is refused');
select is(pg_temp.refused(format('update public.services set price_cents = 700 where id = %L', pg_temp.u(301))), '23514',
  'a regular price below the promotion is refused');
select is(pg_temp.refused(format('update public.services set promo_from = promo_until + 1 where id = %L', pg_temp.u(301))), '23514',
  'a promotion that ends before it starts is refused');

-- the price tag
select is(public.till_terminal_tag_v1(pg_temp.u(501), pg_temp.secret(1)) -> 'item',
  '{"name": "Gift basket", "currency": "EUR", "price_minor": 800, "regular_minor": 1000}'::jsonb,
  'the price tag reads the promotional price and the regular price beside it');

-- a sale at the promotion, and its correction once it is over
select pg_temp.promo(301, -1, 1);
select set_config('t.d', pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(961), format('{"lines": [{"item_id": "%s", "quantity": "2", "supply": "general"}]}', pg_temp.u(301)))), false);
select is(current_setting('t.d')::jsonb #>> '{totals,gross_minor}', '1600', 'a sale while the promotion runs is charged the promotional price');
select set_config('t.r', pg_temp.f(current_setting('t.d'), 'receipt_id'), false);
select set_config('t.f', pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(962), current_setting('t.r'), '[{"kind": "cash", "amount_minor": 1600}]')), false);
select pg_temp.promo(301, -3, -1);
select set_config('t.c', pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(963), current_setting('t.r'), format('{"reason": "returned", "lines": [{"corrects_line_id": "%s", "quantity": "1"}]}',
  (select id from public.counter_receipt_lines where receipt_id = current_setting('t.r')::uuid and line_no = 1)))), false);
select is(current_setting('t.c')::jsonb #>> '{totals,gross_minor}', '800', 'its correction refunds what was charged, the promotion over');

-- the rule is the server's own
select ok(not has_function_privilege('authenticated', 'public.item_promo_price(public.services)', 'execute')
          and not has_function_privilege('anon', 'public.item_promo_price(public.services)', 'execute'),
  'no client role calls the promotion rule');

select * from finish();
rollback;
