-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4479 (1015): a group's tax and receive unit follow the group. An item without a value of its own reads its group's sale VAT, purchase VAT
-- and receive unit as they are NOW, and says where each comes from; a change of the group reaches it at once and never an item that keeps
-- its own; an item sets its own and goes back to the group's; the receive unit converts by the group's factor; a sub-group's value comes
-- before its group's; a rate that is not the business's active one is refused; the stock manager without the finances changes none of
-- them; the till's receipt line takes the sale rate in force. Nothing is written into the item by the group. Rolled back.
begin;
select plan(24);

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
create or replace function pg_temp.sv(p_req int, p_group int, p_exp int, p_body text, p_apply boolean default true, p_user int default 1) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.item_group_save_v1(%L, %L, %L, %s, %L::jsonb, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_group), p_exp, p_body, p_apply))
$f$;
create or replace function pg_temp.asg(p_req int, p_item int, p_exp int, p_group int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.item_group_assign_v1(%L, %L, %L, %s, %L, true)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_item), p_exp, pg_temp.u(p_group)))
$f$;
create or replace function pg_temp.ovr(p_req int, p_item int, p_exp int, p_param text, p_mode text, p_value text default null, p_user int default 1) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.item_override_save_v1(%L, %L, %L, %s, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_item), p_exp, p_param, p_mode, p_value))
$f$;
create or replace function pg_temp.rev(p_item int) returns int language sql stable as $f$
  select stock_revision from public.services where id = pg_temp.u(p_item)
$f$;
create or replace function pg_temp.eff(p_item int, p_param text) returns text language sql stable as $f$
  select coalesce(e -> 'parameters' -> p_param ->> 'value', 'null') || '|' || (e -> 'parameters' -> p_param ->> 'source')
    from (select public.item_effective_core(pg_temp.u(p_item)) e) x
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'grouptax-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Group tax', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockItemGroups": true}', '{"admin": ["manageStock", "manageServices"]}'),
  (pg_temp.u(102), 'Other', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{"services": true, "stockManagement": true, "stockItemGroups": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(2), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(601), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard'),
  (pg_temp.u(602), pg_temp.u(101), 'Reduced', 5.5, 'S', false, 'reduced'),
  (pg_temp.u(603), pg_temp.u(101), 'Super reduced', 2.1, 'S', false, 'reduced'),
  (pg_temp.u(699), pg_temp.u(102), 'Foreign', 7, 'S', true, 'standard');
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'carton', 'Carton', 'package', 1, 1),
  (pg_temp.u(101), 'pallet', 'Pallet', 'package', 1, 1);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Mug one', 100, true, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Mug two', 100, true, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Mug three', 100, true, 'piece', 'none', true);

-- the group sells at 5,5 %, buys at 20 %, and receives in cartons of 12; two items belong to it
select pg_temp.sv(901, 501, 0, format('{"name": "Mugs", "parameters": {"vat_rate_id": "%s", "default_purchase_vat_rate_id": "%s", "default_receive_unit": "carton", "default_receive_factor_num": 12, "default_receive_factor_den": 1}}', pg_temp.u(602), pg_temp.u(601)));
select pg_temp.asg(902, 301, pg_temp.rev(301), 501);
select pg_temp.asg(903, 302, pg_temp.rev(302), 501);

select is(pg_temp.eff(301, 'vat_rate_id'), pg_temp.u(602)::text || '|group', 'an item of the group reads the group''s sale rate, and says where it comes from');
select is(pg_temp.eff(301, 'default_purchase_vat_rate_id'), pg_temp.u(601)::text || '|group', 'and its purchase rate');
select is(pg_temp.eff(301, 'default_receive_unit'), 'carton|group', 'and its receive unit');
select is((select vat_rate_id from public.services where id = pg_temp.u(301)), null, 'nothing is written into the item: it inherits');
select is(pg_temp.eff(303, 'vat_rate_id'), 'null|none', 'an item outside the group has none');
select is(public.item_rate_in_force(pg_temp.u(101), pg_temp.u(301), 'vat_rate_id'), pg_temp.u(602), 'the rate the server resolves for an item is the group''s');

-- the receive unit converts by the group's factor
select is((select f.num || '/' || f.den from public.unit_factor(pg_temp.u(101), pg_temp.u(301), 'carton', 'piece') f), '12/1', 'goods received in the group''s unit convert to the inventory unit by its factor');

-- the item keeps its own rate
select is(pg_temp.ovr(904, 302, pg_temp.rev(302), 'vat_rate_id', 'set', format('"%s"', pg_temp.u(603)))::jsonb -> 'effective' ->> 'source', 'item', 'an item sets its own sale rate');
select is(public.item_rate_in_force(pg_temp.u(101), pg_temp.u(302), 'vat_rate_id'), pg_temp.u(603), 'and the server resolves that one');

-- the group changes: the inheriting item follows, the other keeps its own
select is(pg_temp.sv(905, 501, 1, format('{"parameters": {"vat_rate_id": "%s"}}', pg_temp.u(601)))::jsonb -> 'parameters' -> 'vat_rate_id' ->> 'affected', '1',
  'the change reaches the one item without its own value');
select is(pg_temp.eff(301, 'vat_rate_id'), pg_temp.u(601)::text || '|group', 'the inheriting item reads the new rate at once');
select is(pg_temp.eff(302, 'vat_rate_id'), pg_temp.u(603)::text || '|item', 'the item with its own rate keeps it');
select is(public.standalone_invoice_goods_input(pg_temp.u(101), jsonb_build_object('item_id', pg_temp.u(301)), 0, 'FR', 'FR', 'auto') -> 'input' ->> 'vat_rate_id', pg_temp.u(601)::text,
  'a goods line of the inheriting item is taxed under its group''s rate');

-- back to the group's
select is(pg_temp.ovr(906, 302, pg_temp.rev(302), 'vat_rate_id', 'inherit')::jsonb -> 'effective' ->> 'source', 'group', 'an item goes back to the group''s rate');

-- refusals
select is(pg_temp.ovr(907, 302, pg_temp.rev(302), 'default_purchase_vat_rate_id', 'set', format('"%s"', pg_temp.u(699))), 'ERR DKG11', 'a rate of another business is refused');
select is(pg_temp.ovr(908, 302, pg_temp.rev(302), 'default_receive_unit', 'set', '"zzz"'), 'ERR DKG11', 'a receive unit that is not one of the business''s is refused');

-- the tax and the unit are what an item costs: the stock manager who may not see the finances changes none of them
select is(pg_temp.ovr(909, 301, pg_temp.rev(301), 'default_purchase_vat_rate_id', 'set', format('"%s"', pg_temp.u(603)), 2), 'ERR DKN01', 'a stock manager without the finances cannot give an item its own purchase rate');

-- the service editor writes the table directly: the rates are the business's, and the purchase rate needs the finances
select is(pg_temp.run_as(pg_temp.u(1), format('update public.services set default_purchase_vat_rate_id = %L where id = %L', pg_temp.u(699), pg_temp.u(301))), 'ERR DKG11', 'a rate of another business is refused on a direct write too');
select is(pg_temp.run_as(pg_temp.u(1), format('update public.services set vat_rate_id = %L where id = %L', pg_temp.u(699), pg_temp.u(301))), 'ERR DKG11', 'and so is a sale rate of another business');
select is(pg_temp.run_as(pg_temp.u(2), format('update public.services set default_receive_unit = %L where id = %L', 'carton', pg_temp.u(301))), 'ERR DKN01', 'a direct write of the receive unit without the finances is refused');

-- nor can the move into another group, which changes the purchase rate in force, be made without the finances
select is(pg_temp.run_as(pg_temp.u(2), format('update public.services set group_id = null where id = %L', pg_temp.u(301))), 'ERR DKN01', 'taking an item out of a group whose purchase rate it follows is refused without the finances');
select is(pg_temp.run_as(pg_temp.u(1), format('update public.services set group_id = null where id = %L returning id::text', pg_temp.u(301))), pg_temp.u(301)::text, 'and made with them');

-- every item's rates in force in one call
select is(pg_temp.run_as(pg_temp.u(1), format('select r.vat_rate_id::text || '':'' || coalesce(r.purchase_vat_rate_id::text, ''-'') from public.item_rates_in_force_v1(%L) r where r.item_id = %L', pg_temp.u(101), pg_temp.u(302))),
  pg_temp.u(601)::text || ':' || pg_temp.u(601)::text, 'the rates in force of an item, own or its group''s, in one read');
select is(pg_temp.run_as(pg_temp.u(1), format('select count(*)::text from public.item_rates_in_force_v1(%L)', pg_temp.u(102))), 'ERR DKN01', 'and a business reads only its own');

select * from finish();
rollback;
