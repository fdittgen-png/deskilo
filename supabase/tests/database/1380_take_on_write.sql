-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What was checked is written (1381): items and opening stock through their writers, with places by code or path, rates
-- by percentage and costs before VAT; a file is applied once, 200 lines a call, whoever sends it and however often; what
-- changed since the check is refused or known; the values go after the days the business set, or with the customer, and
-- the file brought again gets them back for the lines that were never written. Rolled back.
begin;
select plan(75);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1381%s', lpad(n::text, 8, '0'))::uuid $f$;
-- What a person gets for a statement: its answer, or the refusal as "ERR code field/reason".
create function pg_temp.run_as(p_user int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text; d text; j jsonb;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate;
    if d like '{%' then j := d::jsonb; v := concat_ws(' ', v, (j ->> 'field') || '/' || (j ->> 'reason'), (j -> 'columns')::text); end if;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create function pg_temp.stage(p_user int, p_req int, p_kind text, p_hash text, p_rows jsonb, p_ws int default 101,
                              p_delegated boolean default false, p_name text default 'file.csv') returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_stage_v1(%L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_kind, p_name, repeat(p_hash, 64), p_rows), p_delegated) $f$;
create function pg_temp.batch(p_kind text, p_hash text, p_ws int default 101) returns uuid language sql stable as $f$
  select id from public.take_on_batches where workspace_id = pg_temp.u(p_ws) and kind = p_kind and sha256 = repeat(p_hash, 64) $f$;
create function pg_temp.checks(p_user int, p_batch uuid, p_ws int default 101, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_check_v1(%L, %L)::text', pg_temp.u(p_ws), p_batch), p_delegated) $f$;
-- The answer in short: lines, accepted, refused, known, left.
create function pg_temp.brief(p_answer text) returns text language sql as $f$
  select case when p_answer like 'ERR%' then p_answer else (select concat_ws(' ', a #>> '{counts,rows}', a #>> '{counts,accepted}',
    a #>> '{counts,refused}', a #>> '{counts,known}', a ->> 'left') from (select p_answer::jsonb a) x) end $f$;
-- One line of a file in short: verdict, code, field, reason, the line it repeats.
create function pg_temp.verdict(p_batch uuid, p_line int) returns text language sql stable as $f$
  select concat_ws(' ', coalesce(verdict, 'open'), refusal ->> 'code', refusal ->> 'field', refusal ->> 'reason', refusal ->> 'line')
    from public.take_on_rows where batch_id = p_batch and line = p_line $f$;
-- How many rows every table holds, and what every number series says: all but the two tables of the files themselves.
create function pg_temp.all_tables() returns jsonb language plpgsql as $f$
declare v jsonb := '{}'; t text; n bigint;
begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
             and c.relname not in ('take_on_batches', 'take_on_rows') order by c.relname collate "C" loop
    execute format('select count(*) from public.%I', t) into n;
    v := v || jsonb_build_object(t, n);
  end loop;
  return v || jsonb_build_object('series', (select jsonb_agg(to_jsonb(s) order by s.journal collate "C", s.workspace_id)
                                              from public.number_sequences s));
end $f$;

create function pg_temp.applies(p_user int, p_batch uuid, p_ws int default 101, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_apply_v1(%L, %L)::text', pg_temp.u(p_ws), p_batch), p_delegated) $f$;
-- The answer of an apply in short: the counts as in brief, how many are still to write, and the state.
create function pg_temp.told(p_answer text) returns text language sql as $f$
  select case when p_answer like 'ERR%' then p_answer else concat_ws(' ', pg_temp.brief(p_answer), p_answer::jsonb ->> 'to_write', p_answer::jsonb ->> 'state') end $f$;
-- Brings a file and has it checked; what the check answers, in short.
create function pg_temp.brought(p_user int, p_req int, p_kind text, p_hash text, p_rows jsonb, p_ws int default 101) returns text language plpgsql as $f$
declare v text := pg_temp.stage(p_user, p_req, p_kind, p_hash, p_rows, p_ws);
begin
  return case when v like 'ERR%' then v else pg_temp.brief(pg_temp.checks(p_user, pg_temp.batch(p_kind, p_hash, p_ws), p_ws)) end;
end $f$;
-- The verdicts of the named lines of a file, one after the other.
create function pg_temp.verdicts(p_batch uuid, p_from int, p_to int) returns text language sql stable as $f$
  select string_agg(pg_temp.verdict(p_batch, n), ', ' order by n) from generate_series(p_from, p_to) n $f$;
create function pg_temp.place(p_path text, p_ws int default 101) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(p_ws) and replace(address_path, chr(31), '>') = p_path $f$;
-- What a line of a stock file became: quantity in the item's unit, the place, the lot's code, its cost and state.
create function pg_temp.opening(p_batch uuid, p_line int) returns text language sql stable as $f$
  select concat_ws(' ', trim_scale(m.quantity), replace(l.address_path, chr(31), '>'), nullif(t.lot_code, ''), t.total_cost_minor, t.cost_state, m.reason)
    from public.take_on_rows r join public.stock_movements m on m.id = r.record_id
    join public.stock_locations l on l.id = m.to_location_id join public.stock_lots t on t.id = m.lot_id
   where r.batch_id = p_batch and r.line = p_line $f$;
-- What an item file made of a line: name, unit, price, rate, home place, barcode.
create function pg_temp.item(p_batch uuid, p_line int) returns text language sql stable as $f$
  select concat_ws(' ', s.name, s.inventory_unit, s.price_cents, trim_scale(v.percent), replace(l.address_path, chr(31), '>'),
                   (select c.code from public.item_codes c where c.item_id = s.id))
    from public.take_on_rows r join public.services s on s.id = r.record_id
    left join public.vat_rates v on v.id = s.vat_rate_id left join public.stock_locations l on l.id = s.home_location_id
   where r.batch_id = p_batch and r.line = p_line $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'takewrite' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Shop ' || n, 'FR', case n when 101 then 'EUR' else 'JPY' end, 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"purchases": true, "supplyExpenses": true, "stockManagement": true, "stockLots": true, "stockTags": true, "services": true, "customRoles": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 looks after its customers; 4 belongs to it without a right; 5 owns the other business, which
-- counts in yen; 6 belongs to none
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(252), pg_temp.u(101), 'customers', array['manageBillingCustomers']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(252), pg_temp.u(202));
delete from public.vat_rates where workspace_id = pg_temp.u(101);
insert into public.vat_rates (workspace_id, label, percent, is_default, active) values
  (pg_temp.u(101), 'Normal', 20, true, true), (pg_temp.u(101), 'Reduced', 5.5, false, true), (pg_temp.u(101), 'Books', 5.5, false, true),
  (pg_temp.u(101), 'Old', 19.6, false, false);
-- A1 stands in both warehouses; one code has a "/" of its own
insert into public.stock_locations (workspace_id, kind, code, name) values (pg_temp.u(101), 'warehouse', 'BACK', 'Back room');
insert into public.stock_locations (workspace_id, kind, code, parent_id) values
  (pg_temp.u(101), 'shelf', 'A1', pg_temp.place('MAIN')), (pg_temp.u(101), 'shelf', 'A1', pg_temp.place('BACK')), (pg_temp.u(101), 'shelf', 'B/1', pg_temp.place('BACK'));
-- what a table asks at the end of a transaction: a customer has its party, which its writer makes in a second step, and
-- a supplier of this one name is wrong
create function pg_temp.at_the_end() returns trigger language plpgsql as $f$
begin
  if tg_table_name = 'suppliers' then
    if new.name = 'Wrong at the end' then raise exception 'wrong at the end' using errcode = 'DKG25'; end if;
  elsif new.status = 'customer' and not exists (select 1 from public.billing_parties p where p.member_id = new.id) then
    raise exception 'a customer without a party' using errcode = 'DKG25';
  end if;
  return null;
end $f$;
create constraint trigger take_on_test_end after insert on public.members deferrable initially deferred for each row execute function pg_temp.at_the_end();
create constraint trigger take_on_test_end after insert on public.suppliers deferrable initially deferred for each row execute function pg_temp.at_the_end();
-- items made by hand: shirts by variant, each with its barcode, and drills counted piece by piece
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(305), pg_temp.u(101), 'Shirts', 900, true, 'piece', 'none', true, null),
  (pg_temp.u(306), pg_temp.u(101), 'Drills', 900, true, 'piece', 'serial', true, 'per_unit');
insert into public.item_variants (id, workspace_id, item_id, canonical) values (pg_temp.u(311), pg_temp.u(101), pg_temp.u(305), 'colour:blue');
insert into public.item_codes (workspace_id, item_id, variant_id, code, kind) values
  (pg_temp.u(101), pg_temp.u(305), null, 'SHIRT', 'own'), (pg_temp.u(101), pg_temp.u(305), pg_temp.u(311), 'SHIRT-BLUE', 'own'),
  (pg_temp.u(101), pg_temp.u(306), null, 'DRILL', 'own');

create temp table files (name text primary key, rows jsonb) on commit drop;
insert into files values
('items', '[{"key": "K-TEA", "name": "Tea", "unit": "piece", "price": "4.50", "vat_rate": "20.0", "barcode": "40170725", "home_place": "MAIN"},
  {"key": "K-CHAIR", "name": "Chair", "unit": "piece", "price": "", "vat_rate": "", "home_place": "MAIN / A1"},
  {"key": "K-OIL", "name": "Oil", "unit": "kg", "price": "12", "home_place": "BACK › B/1"},
  {"key": "K-4", "name": "Comma", "unit": "piece", "price": "1,50"},
  {"key": "K-5", "name": "Too fine", "unit": "piece", "price": "1.005"},
  {"key": "K-6", "name": "Two rates", "unit": "piece", "vat_rate": "5.5"},
  {"key": "K-7", "name": "Old rate", "unit": "piece", "vat_rate": "19.6"},
  {"key": "K-8", "name": "Two places", "unit": "piece", "home_place": "A1"},
  {"key": "K-9", "name": "No place", "unit": "piece", "home_place": "NOWHERE"},
  {"key": "K-10", "name": "No unit", "unit": "blob"},
  {"key": "K-11", "name": "", "unit": "piece"},
  {"key": "K-12", "name": "Below", "unit": "piece", "price": "-1"}]'),
('stock', '[{"item": "K-TEA", "place": "MAIN", "quantity": "14", "unit_cost": "1.2345", "lot": "L-2024"},
  {"item": "K-OIL", "place": "BACK/A1", "quantity": "500", "unit": "g", "unit_cost": "0.0123"},
  {"item": "K-CHAIR", "place": "MAIN › A1", "quantity": "3", "unit_cost": ""},
  {"item": "SHIRT-BLUE", "place": "MAIN", "quantity": "5", "unit_cost": "2"},
  {"item": "NOPE", "place": "MAIN", "quantity": "1"},
  {"item": "K-TEA", "place": "A1", "quantity": "1"},
  {"item": "K-TEA", "place": "NOWHERE", "quantity": "1"},
  {"item": "K-CHAIR", "place": "BACK", "quantity": "0"},
  {"item": "K-TEA", "place": "BACK/B/1", "quantity": "1,5"},
  {"item": "K-TEA", "place": "BACK / A1", "quantity": "1", "unit_cost": "-1"},
  {"item": "K-OIL", "place": "BACK", "quantity": "1"},
  {"item": "SHIRT", "place": "MAIN", "quantity": "1"},
  {"item": "K-TEA", "place": "", "quantity": "1"},
  {"item": "K-CHAIR", "place": "MAIN", "quantity": ""},
  {"item": "DRILL", "place": "MAIN", "quantity": "2"},
  {"item": "40170725", "place": "MAIN", "quantity": "1"}]');

-- ── items ──
create temp table traces (name text primary key, held jsonb) on commit drop;
do $d$ begin perform pg_temp.stage(1, 1, 'items', 'a', (select rows from files where name = 'items')); end $d$;
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('items', 'a'))), 'ERR DKG11 batch/unchecked', 'a file nobody checked is not written');
insert into traces select 'items', pg_temp.all_tables();
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('items', 'a'))), '12 3 9 0 0', 'every item has its verdict');
select is(pg_temp.all_tables(), (select held from traces where name = 'items'), 'the check of the items leaves no trace');
select is(pg_temp.verdicts(pg_temp.batch('items', 'a'), 4, 5) || ', ' || pg_temp.verdict(pg_temp.batch('items', 'a'), 12),
  'refused DKG11 price malformed, refused DKG11 price malformed, refused DKG11 price malformed', 'a comma, more decimals than the money has and a price below zero are refused');
select is(pg_temp.verdicts(pg_temp.batch('items', 'a'), 6, 7), 'refused DKG11 vat_rate ambiguous, refused DKG11 vat_rate unknown', 'a rate is one active rate of the business');
select is(pg_temp.verdicts(pg_temp.batch('items', 'a'), 8, 9), 'refused DKG11 home_place ambiguous, refused DKG11 home_place unknown', 'a place is one place of the business');
select is(pg_temp.verdicts(pg_temp.batch('items', 'a'), 10, 11), 'refused DKG11 inventory_unit unit_unknown, refused 22023', 'what the writer refuses keeps its words');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('items', 'a'))), '12 3 9 0 0 0 applied', 'the good items are written, the refused ones stay refused');
select is(pg_temp.item(pg_temp.batch('items', 'a'), 1), 'Tea piece 450 20 MAIN 40170725', 'an item has the price, rate, place and barcode of the file');
select is(pg_temp.item(pg_temp.batch('items', 'a'), 2), 'Chair piece 0 MAIN>A1', 'an item without a price is kept with the price 0, and its place is found by its path with "/"');
select is(pg_temp.item(pg_temp.batch('items', 'a'), 3), 'Oil kg 1200 BACK>B/1', 'or as the app shows it, also when a code has a "/" of its own');
insert into traces select 'items written', pg_temp.all_tables();
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('items', 'a'))), '12 3 9 0 0 0 applied', 'the same call again answers the same');
select is(pg_temp.all_tables(), (select held from traces where name = 'items written'), 'and writes nothing');
select is(pg_temp.brought(1, 2, 'items', 'b', '[{"key": "K-TEA", "name": "Tea again", "unit": "piece"}]'), '1 0 0 1 0', 'a key that was written is known in the next file');

-- ── stock ──
-- typed by hand: an opening of the oil in the back room
create temp table hand on commit drop as select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(910),
  jsonb_build_array(jsonb_build_object('item_id', (select id from public.services where workspace_id = pg_temp.u(101) and name = 'Oil'), 'quantity', '4',
    'from', public.stock_place(pg_temp.u(101), 'opening'), 'to', pg_temp.place('BACK'), 'new_lot', '{"cost_state": "unknown"}'::jsonb)), 'opening')) answer;
do $d$ begin perform pg_temp.stage(1, 3, 'stock', 'a', (select rows from files where name = 'stock')); end $d$;
insert into traces select 'stock', pg_temp.all_tables();
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('stock', 'a'))), '16 5 11 0 0', 'every line of stock has its verdict');
select is(pg_temp.all_tables(), (select held from traces where name = 'stock'), 'the check of the stock leaves no trace');
select is(pg_temp.verdicts(pg_temp.batch('stock', 'a'), 5, 7), 'refused DKG11 item unknown, refused DKG11 place ambiguous, refused DKG11 place unknown', 'an item nobody brought, a place that is two and one that is none are refused');
select is(pg_temp.verdicts(pg_temp.batch('stock', 'a'), 8, 10), 'refused DKG07, refused DKG11 quantity malformed, refused DKG11 unit_cost malformed', 'so are nothing, a comma and a cost below zero');
select is(pg_temp.verdict(pg_temp.batch('stock', 'a'), 11), 'refused DKG11 place opening_exists', 'an opening typed by hand is not brought a second time');
select is(pg_temp.verdicts(pg_temp.batch('stock', 'a'), 12, 14), 'refused DKG12, refused DKG11 place missing, refused DKG11 quantity missing', 'an item with variants needs one of them, and a line its place and quantity');
select is(pg_temp.verdict(pg_temp.batch('stock', 'a'), 15), 'refused DKG25', 'goods counted piece by piece need the tag of each');
-- as if the pieces had come to be counted after the check: the line after it is written all the same
update public.take_on_rows set verdict = 'accepted', refusal = null where batch_id = pg_temp.batch('stock', 'a') and line = 15;
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('stock', 'a'))), '16 4 12 0 0 0 applied', 'the good lines are written, what became wrong since the check is refused');
select is(pg_temp.verdicts(pg_temp.batch('stock', 'a'), 15, 16), 'refused DKG25, refused DKG11 place opening_exists', 'also the same item under another name at the same place');
select is(pg_temp.opening(pg_temp.batch('stock', 'a'), 1), '14 MAIN L-2024 1728 known opening', 'a cost with four decimals is rounded once, for all of it');
select is(pg_temp.opening(pg_temp.batch('stock', 'a'), 2), '0.5 BACK>A1 615 known opening', 'a cost is that of the unit the line names');
select is(pg_temp.opening(pg_temp.batch('stock', 'a'), 3), '3 MAIN>A1 0 unknown opening', 'a cost nobody knows is unknown, not nothing');
select is((select m.variant_id from public.stock_movements m join public.take_on_rows r on r.record_id = m.id where r.batch_id = pg_temp.batch('stock', 'a') and r.line = 4), pg_temp.u(311), 'a barcode may name a variant');
insert into traces select 'stock written', pg_temp.all_tables();
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('stock', 'a'))), '16 4 12 0 0 0 applied', 'the stock applied again answers the same');
select is(pg_temp.all_tables(), (select held from traces where name = 'stock written'), 'and moves nothing');
select is(pg_temp.brought(1, 4, 'stock', 'b', '[{"item": "K-TEA", "place": "MAIN", "quantity": "9"}, {"item": "K-TEA", "place": "BACK/B/1", "quantity": "9"}]'), '2 1 0 1 0', 'an opening of an earlier file is known, at another place it is new');
-- a business that counts in yen
select is(pg_temp.brought(5, 5, 'items', 'a', '[{"key": "Y-1", "name": "Bowl", "unit": "piece", "price": "1200"}, {"key": "Y-2", "name": "Cup", "unit": "piece", "price": "12.50"}]', 102), '2 1 1 0 0', 'a money without decimals takes none');
do $d$ begin perform pg_temp.applies(5, pg_temp.batch('items', 'a', 102), 102); end $d$;
select is((select price_cents from public.services where workspace_id = pg_temp.u(102) and name = 'Bowl'), 1200, 'and 1200 yen are 1200');
select is(pg_temp.brought(5, 6, 'stock', 'a', '[{"item": "Y-1", "place": "MAIN", "quantity": "3", "unit_cost": "33.3333"}, {"item": "K-TEA", "place": "MAIN", "quantity": "3"}]', 102), '2 1 1 0 0', 'an item of another business is none here');
do $d$ begin perform pg_temp.applies(5, pg_temp.batch('stock', 'a', 102), 102); end $d$;
select is(pg_temp.opening(pg_temp.batch('stock', 'a', 102), 1), '3 MAIN 100 known opening', 'its cost is rounded to a whole yen');

-- ── customers and suppliers ──
do $d$ begin
  perform pg_temp.stage(1, 7, 'customers', 'a', (select jsonb_agg(jsonb_build_object('key', 'C-' || n, 'company', 'Company ' || n) order by n) from generate_series(1, 201) n));
  perform pg_temp.checks(1, pg_temp.batch('customers', 'a'));
end $d$;
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'a'))), 'ERR DKG11 batch/unchecked', 'a line without a verdict keeps the whole file back');
do $d$ begin for i in 1..2 loop perform pg_temp.checks(1, pg_temp.batch('customers', 'a')); end loop; end $d$;
-- another file with one of the keys is checked while nothing is written yet
select is(pg_temp.brought(1, 8, 'customers', 'b', '[{"key": "C-1", "company": "Company 1"}, {"key": "C-new", "company": "New"}]'), '2 2 0 0 0', 'a key nobody wrote yet is accepted in two files');
select is(pg_temp.applies(4, pg_temp.batch('customers', 'a')) || ', ' || pg_temp.applies(6, pg_temp.batch('customers', 'a')) || ', ' || pg_temp.applies(5, pg_temp.batch('customers', 'a'))
  || ', ' || pg_temp.applies(5, pg_temp.batch('customers', 'a'), 102) || ', ' || pg_temp.applies(1, pg_temp.batch('customers', 'a'), p_delegated => true) || ', ' || pg_temp.applies(2, pg_temp.batch('items', 'a')),
  'ERR DKN01, ERR DKN01, ERR DKN01, ERR DKG11 batch/unknown, ERR DKU02, ERR DKN01', 'whoever may not write the kind, a stranger, another business and an assistant write nothing');
select is(pg_temp.told(pg_temp.applies(2, pg_temp.batch('customers', 'a'))), '201 201 0 0 0 1 applying', 'another person with the right writes the file, 200 lines a call');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'a'))), '201 201 0 0 0 0 applied', 'the next call writes the rest');
do $d$ begin perform pg_temp.applies(1, pg_temp.batch('customers', 'a')); end $d$;
select is((select concat_ws(' ', count(*), count(distinct p.member_id), count(distinct r.record_id)) from public.billing_parties p join public.take_on_rows r on r.record_id = p.member_id
  where p.workspace_id = pg_temp.u(101) and p.company like 'Company %'), '201 201 201', 'each customer exists once, and its line names it');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'b'))), '2 1 0 1 0 0 applied', 'a key another file wrote since the check is known');
select is((select b.record_id = a.record_id and b.applied_at is null from public.take_on_rows a, public.take_on_rows b where a.batch_id = pg_temp.batch('customers', 'a') and a.line = 1
  and b.batch_id = pg_temp.batch('customers', 'b') and b.line = 1), true, 'with the record made then');
select is(pg_temp.brought(1, 9, 'suppliers', 'a', '[{"key": "S-1", "name": "Paper Mill", "vat_id": "FR40303265045"}, {"key": "S-2", "name": "Ink"}]'), '2 2 0 0 0', 'two suppliers are good when they are checked');
do $d$ begin perform pg_temp.run_as(1, format('select public.save_supplier(%L, null, %L, %L, null, null, null, null, %L, %L, %L)::text', pg_temp.u(101), 'Mill', 'FR40303265045', 'FR', '', 'L-1')); end $d$;
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('suppliers', 'a'))), '2 1 1 0 0 0 applied', 'a VAT number that came in between refuses its line alone');
select is((select refusal ->> 'message' from public.take_on_rows where batch_id = pg_temp.batch('suppliers', 'a') and line = 1), 'another supplier already has this tax identifier', 'in the words of the writer');
do $d$ begin perform pg_temp.applies(1, pg_temp.batch('suppliers', 'a')); end $d$;
select is((select count(*) from public.suppliers where workspace_id = pg_temp.u(101) and name = 'Ink'), 1::bigint, 'a supplier is written once too');
select is(pg_temp.brought(1, 17, 'suppliers', 'b', '[{"key": "S-3", "name": "Pens"}, {"key": "S-4", "name": "Wrong at the end"}, {"key": "S-5", "name": "Glue"}]'),
  '3 2 1 0 0', 'three suppliers are checked');
select is(pg_temp.verdict(pg_temp.batch('suppliers', 'b'), 2), 'refused DKG25', 'what a table asks at the end of a transaction is a verdict too');
update public.take_on_rows set verdict = 'accepted', refusal = null where batch_id = pg_temp.batch('suppliers', 'b') and line = 2;
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('suppliers', 'b'))), '3 2 1 0 0 0 applied', 'asked at the writing it stops its own line alone');
select is(pg_temp.verdict(pg_temp.batch('suppliers', 'b'), 2), 'refused DKG25', 'and that line says so');

-- ── the values go after the days ──
do $d$ begin
  perform pg_temp.brought(1, 10, 'customers', 'c', '[{"key": "D-1", "company": "Written"}, {"key": "D-2", "company": "Late", "capacity": "firm"}, {"key": "", "company": "No key"}]');
  perform pg_temp.applies(1, pg_temp.batch('customers', 'c'));
  perform pg_temp.brought(1, 11, 'customers', 'd', '[{"key": "E-1", "company": "First"}, {"key": "E-2", "company": "Second"}, {"key": "E-3", "email": "x@secret.test"}]');
  perform pg_temp.stage(1, 12, 'customers', 'e', '[{"key": "F-1", "company": "Unchecked"}]');
  perform pg_temp.stage(5, 13, 'customers', 'a', '[{"key": "J-1", "company": "Elsewhere"}]', 102);
end $d$;
-- the first line of the file was written, the second not yet: a call that stopped in between
do $d$ declare v_line uuid; begin
  update public.take_on_rows set verdict = 'refused', refusal = '{"code": "X"}' where batch_id = pg_temp.batch('customers', 'd') and line = 2;
  perform pg_temp.applies(1, pg_temp.batch('customers', 'd'));
  update public.take_on_rows set verdict = 'accepted', refusal = null where batch_id = pg_temp.batch('customers', 'd') and line = 2;
end $d$;
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'take_on.keep_days', '10'::jsonb);
update public.take_on_batches set brought_at = now() - interval '10 days' where kind = 'customers' and sha256 in (repeat('a', 64), repeat('c', 64), repeat('d', 64), repeat('e', 64));
select is(public.take_on_values_purge(), 0, 'on the last day the values are still there');
update public.take_on_batches set brought_at = brought_at - interval '1 second' where brought_at < now();
select is(public.take_on_values_purge(), 208, 'after it they go, by the days the business itself set');
select is((select count(*) from public.take_on_rows r where r.batch_id in (pg_temp.batch('customers', 'a'), pg_temp.batch('customers', 'c'), pg_temp.batch('customers', 'd'))
  and (r.data is not null or r.remarks is not null or r.refusal ? 'message')), 0::bigint, 'values, remarks and the words of a refusal are gone');
select is((select data ->> 'company' from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a', 102)), 'Elsewhere', 'a business that keeps them longer still has them');
select is((select count(*) from public.take_on_rows where batch_id = pg_temp.batch('customers', 'b') and data is null), 0::bigint, 'so has a file brought later');
select is((select string_agg(concat_ws(' ', key, verdict, refusal ->> 'code', refusal ->> 'field', refusal ->> 'reason', record_id is not null, applied_at is not null), ', ' order by line)
  from public.take_on_rows where batch_id = pg_temp.batch('customers', 'c')), 'D-1 accepted t t, D-2 refused DKG11 capacity unknown f f,  refused DKG11 key missing f f', 'key, verdict and record stay');
select is(public.take_on_values_purge(), 0, 'the next day finds nothing left to empty');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'c'))), '3 1 2 0 0 0 applied', 'a file that was written answers as before');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'd'))) || ', ' || pg_temp.checks(1, pg_temp.batch('customers', 'e')), 'ERR DKG11 batch/values_gone, ERR DKG11 batch/values_gone',
  'a file with lines left to write or to check says that its values are gone');
select is(pg_temp.stage(1, 14, 'customers', 'd', '[{"key": "E-1", "company": "First"}, {"key": "Z-9", "company": "Another"}, {"key": "E-3"}]') || ', ' || pg_temp.stage(1, 14, 'customers', 'd', '[{"key": "E-1"}]'),
  'ERR DKG11 rows/other_file, ERR DKG11 rows/other_file', 'other lines are not taken for the file');
select is(pg_temp.stage(1, 14, 'customers', 'd', '[{"key": "E-1", "company": "First"}, {"key": "E-2", "company": "Second"}, {"key": "E-3", "email": "x@secret.test"}]')::jsonb - 'file_name' - 'kind',
  jsonb_build_object('batch_id', pg_temp.batch('customers', 'd'), 'state', 'applying', 'counts', '{"rows": 3, "accepted": 1, "refused": 0, "known": 0}'::jsonb, 'left', 2, 'to_write', 0, 'written', 1),
  'the same file brought again is the same batch, its lines without a record are to be checked anew');
select is((select string_agg(concat_ws(' ', line, data ->> 'company', data ->> 'email', data is null), ', ' order by line) from public.take_on_rows where batch_id = pg_temp.batch('customers', 'd')),
  '1 t, 2 Second f, 3 x@secret.test f', 'and only they have their values back');
select is(public.take_on_values_purge(), 0, 'their days begin anew');
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'd'))) || ', ' || pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', 'd'))), '3 2 1 0 0, 3 2 1 0 0 0 applied', 'they are checked and written');
select is((select count(*) from public.billing_parties where workspace_id = pg_temp.u(101) and company in ('First', 'Second')), 2::bigint, 'each once');

-- ── the values go with the customer ──
do $d$ begin
  perform pg_temp.brought(1, 15, 'customers', '1', '[{"key": "G-1", "company": "Passer-by"}, {"key": "G-2", "company": "Stays"}]');
  perform pg_temp.applies(1, pg_temp.batch('customers', '1'));
  perform pg_temp.brought(1, 16, 'customers', '2', '[{"key": "G-1", "company": "Passer-by again"}]');
end $d$;
create temp table gone on commit drop as select record_id id from public.take_on_rows where batch_id = pg_temp.batch('customers', '1') and line = 1;
update public.members set one_time = true where id = (select id from gone);
select is(public.one_time_customer_release(pg_temp.u(101), (select id from gone)), true, 'a customer of one sale is released');
select is((select string_agg(concat_ws(' ', b.sha256 = repeat('1', 64), r.key, r.verdict, r.record_id = (select id from gone), r.data is null, r.remarks is null), ', ' order by b.sha256, r.line)
  from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id where b.sha256 in (repeat('1', 64), repeat('2', 64)) and b.workspace_id = pg_temp.u(101)),
  't G-1 accepted t t t, t G-2 accepted f f f, f G-1 known t t t', 'and the values of every line that brought it are gone at once, those of others not');
-- a line with the same old key in a file that is checked and not written yet speaks of the same person
do $d$ begin
  perform pg_temp.brought(1, 18, 'customers', '3', '[{"key": "H-1", "company": "Passer-by"}, {"key": "H-2", "company": "Waits"}, {"key": "H-1", "company": "Twice"}]');
  perform pg_temp.brought(1, 19, 'customers', '4', '[{"key": "H-1", "company": "Passer-by"}]');
  perform pg_temp.applies(1, pg_temp.batch('customers', '4'));
end $d$;
create temp table also_gone on commit drop as select record_id id from public.take_on_rows where batch_id = pg_temp.batch('customers', '4') and line = 1;
update public.members set one_time = true where id = (select id from also_gone);
do $d$ begin perform public.one_time_customer_release(pg_temp.u(101), (select id from also_gone)); end $d$;
select is((select string_agg(concat_ws(' ', r.key, r.verdict, r.record_id = (select id from also_gone), r.data is null, r.refusal ? 'message'), ', ' order by r.line)
  from public.take_on_rows r where r.batch_id = pg_temp.batch('customers', '3')),
  'H-1 known t t, H-2 accepted f, H-1 refused t f', 'a line with the same old key in a file not written yet is known, and what it said is gone with the person');
select is(pg_temp.told(pg_temp.applies(1, pg_temp.batch('customers', '3'))), '3 1 1 1 0 0 applied', 'the rest of that file is written as before');
select is(pg_temp.brought(1, 20, 'customers', '5', '[{"key": "H-1", "company": "Passer-by"}, {"key": "H-2", "company": "Waits"}]'), '2 0 0 2 0', 'a file that names both again finds them there already');
select is((select string_agg(concat_ws(' ', key, data is null, remarks is null), ', ' order by line) from public.take_on_rows where batch_id = pg_temp.batch('customers', '5')),
  'H-1 t t, H-2 f f', 'and keeps nothing it says about the person who left');
update public.take_on_rows set record_id = pg_temp.u(204) where batch_id = pg_temp.batch('customers', '1') and line = 2;
select is(pg_temp.run_as(4, format('select public.erase_my_membership(%L)::text', pg_temp.u(101))), '', 'a person leaves and erases the membership');
select is((select concat_ws(' ', key, data is null, remarks is null) from public.take_on_rows where batch_id = pg_temp.batch('customers', '1') and line = 2), 'G-2 t t', 'the values of the person''s line are gone at once');
select is(has_function_privilege('authenticated', 'public.take_on_values_purge()', 'execute'), false, 'nobody empties a file by hand');

-- ── a file taken back ──
update public.take_on_batches set state = 'undone' where id = pg_temp.batch('stock', 'a');
select is(pg_temp.applies(1, pg_temp.batch('stock', 'a')), 'ERR DKG11 batch/undone', 'a file taken back is not written again by this call');

select * from finish();
rollback;
