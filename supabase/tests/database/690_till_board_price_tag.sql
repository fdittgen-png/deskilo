-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4472 (1089): a till board may be a price tag of one item. The owner chooses it; the board reads that item's name,
-- its price and the business's currency, and nothing else. An item of another business, a non-owner, a till with an
-- item and an item not sold are refused; a till board reads no tag, a tag gets no cashier, an item no longer sold
-- shows no item and (1141) says one was chosen, a tag with no item says none was, a removed tag reads nothing, and
-- no client role calls the board's read. Rolled back.
begin;
select plan(16);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.secret(n int) returns text language sql immutable as $f$
  select lpad(to_hex(n), 64, '0')
$f$;
create or replace function pg_temp.sha(n int) returns text language sql immutable as $f$
  select encode(extensions.digest(decode(pg_temp.secret(n), 'hex'), 'sha256'), 'hex')
$f$;
create or replace function pg_temp.set_(p_user int, p_terminal int, p_purpose text, p_item int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.till_terminal_purpose_set_v1(%L, %L, %L)::text',
    pg_temp.u(p_terminal), p_purpose, case when p_item > 0 then pg_temp.u(p_item) end))
$f$;
create or replace function pg_temp.tag(p_device int, p_secret int) returns jsonb language sql as $f$
  select public.till_terminal_tag_v1(pg_temp.u(p_device), pg_temp.secret(p_secret))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ttag-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Price tags FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterEmbeddedTerminal": true}'),
  (pg_temp.u(102), 'Price tags elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active');   -- an admin, not the owner
insert into public.counter_tills (id, workspace_id, name, active) values (pg_temp.u(401), pg_temp.u(101), 'Front counter', true);
insert into public.services (id, workspace_id, name, price_cents) values
  (pg_temp.u(301), pg_temp.u(101), 'Espresso', 250),
  (pg_temp.u(302), pg_temp.u(101), 'Croissant', 180),
  (pg_temp.u(303), pg_temp.u(102), 'Another business''s tea', 300);
insert into public.till_terminals (id, workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, approved_at)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(401), pg_temp.u(501), 'ideaspark_st7789_v1', 'AB12-CD34', '1.0.4', 'v1', pg_temp.sha(1), 'paired', now()),
       (pg_temp.u(602), pg_temp.u(101), pg_temp.u(401), pg_temp.u(502), 'lcdwiki_e32r40t_v1', 'AB12-CD35', '1.0.4', 'v1', pg_temp.sha(2), 'paired', now());

select is(pg_temp.set_(1, 601, 'price_tag', 301), 'true', 'the owner makes a board the price tag of an item');
select is(pg_temp.tag(501, 1), '{"ok": true, "chosen": true, "item": {"name": "Espresso", "currency": "EUR", "price_minor": 250}}'::jsonb,
  'the tag reads its item''s name, its price and the currency, and nothing else');
select is(pg_temp.set_(1, 601, 'price_tag', 303), 'ERR DKL02', 'an item of another business is refused');
select is(pg_temp.set_(2, 601, 'price_tag', 302), 'ERR DKN01', 'an admin who is not the owner chooses no purpose');
select is(pg_temp.set_(1, 602, 'till', 302), 'ERR DKL02', 'a till names no item');
select is(pg_temp.tag(501, 1) -> 'item' ->> 'name', 'Espresso', 'a refused choice leaves the tag as it was');
select is(pg_temp.tag(502, 2) ->> 'reason', 'purpose_till', 'a till board reads no tag');
select is(pg_temp.tag(501, 2) ->> 'reason', 'pair_proof_invalid', 'another board''s secret reads nothing');
select is(public.till_terminal_lease_request_v1(pg_temp.u(501), pg_temp.secret(1), repeat('c', 64)) ->> 'reason', 'purpose_price_tag',
  'a price tag asks for no cashier');
select ok((select (r -> 'purpose')::text || (r -> 'tag_item_name')::text
             from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.till_terminals_v1(%L)::text', pg_temp.u(101)))::jsonb) r
            where r ->> 'id' = pg_temp.u(601)::text) = '"price_tag""Espresso"',
  'the owner''s list names the board''s purpose and its item');
select is((select string_agg(r ->> 'id', ',')
             from jsonb_array_elements(pg_temp.run_as(pg_temp.u(1), format('select public.till_terminal_cashier_boards_v1(%L)::text', pg_temp.u(101)))::jsonb) r),
  pg_temp.u(602)::text, 'whom may sell sees the till only, not the price tag');
update public.services set active = false where id = pg_temp.u(301);
select is(pg_temp.tag(501, 1), '{"ok": true, "chosen": true, "item": null}'::jsonb,
  'an item no longer sold shows no item, and says one was chosen: the board says it is no longer for sale');
update public.till_terminals set purpose = 'price_tag', tag_item_id = null where id = pg_temp.u(602);
select is(pg_temp.tag(502, 2), '{"ok": true, "chosen": false, "item": null}'::jsonb, 'a tag with no item chosen says so');
update public.till_terminals set status = 'revoked', revoked_at = now(), approved_at = null where id = pg_temp.u(601);
select is(pg_temp.tag(501, 1) ->> 'reason', 'device_revoked', 'a removed tag reads nothing');
select ok(not has_function_privilege('authenticated', 'public.till_terminal_tag_v1(uuid, text)', 'execute'),
  'a signed-in person does not call the board''s read');
select ok(not has_function_privilege('anon', 'public.till_terminal_tag_v1(uuid, text)', 'execute'),
  'nor does anyone signed out');

select * from finish();
rollback;
