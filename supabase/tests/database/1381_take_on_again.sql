-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What was taken back comes again (1383): the same file brings the same records back with their numbers, values and goods;
-- a corrected file puts its own values on them, also numbers and barcodes that were swapped; an item that moved keeps its
-- unit; whom somebody brought back by hand is known; of an erased customer no value is left. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1383%s', lpad(n::text, 8, '0'))::uuid $f$;
-- What a person gets for a statement: its answer, or the refusal as "ERR code field/reason".
create function pg_temp.run_as(p_user int, p_sql text, p_delegated boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate;
    if d like '{%' then v := concat_ws(' ', v, (d::jsonb ->> 'field') || '/' || (d::jsonb ->> 'reason')); end if;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- volatile, so that a test may bring a file and ask for it in one statement
create function pg_temp.batch(p_hash text) returns uuid language sql volatile as $f$
  select id from public.take_on_batches where workspace_id = pg_temp.u(101) and sha256 = repeat(p_hash, 64) $f$;
create function pg_temp.stage(p_kind text, p_hash text, p_rows jsonb) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.take_on_stage_v1(%L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), gen_random_uuid(), p_kind, 'file.csv', repeat(p_hash, 64), p_rows)) $f$;
-- One call of check, apply or undo.
create function pg_temp.call(p_step text, p_hash text, p_user int default 1, p_ws int default 101, p_delegated boolean default false)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.take_on_%s_v1(%L, %L)::text', p_step, pg_temp.u(p_ws), pg_temp.batch(p_hash)), p_delegated) $f$;
-- An answer in short: the state, lines accepted, refused, known, to check, to write and standing; then the records in use.
create function pg_temp.told(p_answer text) returns text language sql as $f$
  select case when p_answer like 'ERR%' then p_answer else (select concat_ws(' ', a ->> 'state', a #>> '{counts,accepted}',
    a #>> '{counts,refused}', a #>> '{counts,known}', a ->> 'left', a ->> 'to_write', a ->> 'written', 'used ' || (a ->> 'in_use_count'))
    from (select p_answer::jsonb a) x) end $f$;
-- What stands in the list of an answer: line, key and words of each.
create function pg_temp.used(p_answer text) returns text language sql as $f$
  select case when p_answer like 'ERR%' then p_answer else (select string_agg(concat_ws(' ', e ->> 'line', e ->> 'key', e ->> 'used_by'), ', ' order by n)
    from jsonb_array_elements(p_answer::jsonb -> 'in_use') with ordinality x(e, n)) end $f$;
-- Brings a file, has it checked and written, up to the end; what the last call says.
create function pg_temp.bring(p_kind text, p_hash text, p_rows jsonb) returns text language plpgsql as $f$
declare v text := pg_temp.stage(p_kind, p_hash, p_rows);
begin
  while v not like 'ERR%' and (v::jsonb ->> 'left')::int > 0 loop v := pg_temp.call('check', p_hash); end loop;
  if v not like 'ERR%' then v := pg_temp.call('apply', p_hash); end if;
  while v not like 'ERR%' and (v::jsonb ->> 'to_write')::int > 0 loop v := pg_temp.call('apply', p_hash); end loop;
  return pg_temp.told(v);
end $f$;
create function pg_temp.undo(p_hash text) returns text language sql as $f$ select pg_temp.told(pg_temp.call('undo', p_hash)) $f$;
create function pg_temp.record(p_hash text, p_line int) returns uuid language sql volatile as $f$
  select record_id from public.take_on_rows where batch_id = pg_temp.batch(p_hash) and line = p_line $f$;
-- The goods there are: item, place, quantity and what they cost, whatever their lots are called.
create function pg_temp.goods() returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', x.name, x.code, trim_scale(x.quantity), x.cost), ', ' order by x.name collate "C", x.code collate "C")
    from (select s.name, l.code, sum(b.quantity) quantity, trim_scale(round(sum(b.quantity * t.total_cost_minor / t.quantity_received), 2)) cost
            from public.stock_balances b join public.services s on s.id = b.item_id join public.stock_locations l on l.id = b.location_id
            join public.stock_lots t on t.id = b.lot_id
           where b.workspace_id = pg_temp.u(101) and b.quantity > 0 and not public.stock_place_is_virtual(l.id) group by s.name, l.code) x $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'takeagain' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Shop ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"purchases": true, "supplyExpenses": true, "stockManagement": true, "stockLots": true, "services": true, "customRoles": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 looks after its customers; 4 belongs to it without a right; 5 owns the other business; 6 belongs to none
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(252), pg_temp.u(101), 'customers', array['manageBillingCustomers']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(252), pg_temp.u(202));
insert into public.stock_locations (workspace_id, kind, code, name) values (pg_temp.u(101), 'warehouse', 'BACK', 'Back room');

create temp table files (name text primary key, rows jsonb) on commit drop;
insert into files values
('customers', '[{"key": "C-1", "company": "Lemon SA", "vat_id": "FR40303265045", "email": "a@lemon.test", "city": "Lyon", "country_code": "FR", "capacity": "business"},
  {"key": "C-2", "first_name": "Ada", "last_name": "Moreau", "phone": "0102"}, {"key": "C-3", "company": "Plum"}]'),
('suppliers', '[{"key": "S-1", "name": "Mill", "vat_id": "FR40303265045", "number": "M-1", "city": "Metz"}, {"key": "S-2", "name": "Quarry", "vat_id": "DE136695976", "number": "Q-1"}]'),
('items', '[{"key": "I-1", "name": "Tea", "unit": "piece", "price": "4.50", "barcode": "TEA", "home_place": "MAIN"},
  {"key": "I-2", "name": "Chair", "unit": "piece", "price": "90", "barcode": "CHAIR"}, {"key": "I-3", "name": "Oil", "unit": "kg"}]'),
('stock', '[{"item": "I-1", "place": "MAIN", "quantity": "14", "unit_cost": "1.25", "lot": "L-1"}, {"item": "I-3", "place": "BACK", "quantity": "2.5", "unit_cost": "8"}]');
create function pg_temp.rows(p_name text) returns jsonb language sql stable as $f$ select rows from files where name = p_name $f$;
create temp table kept (name text primary key, value text) on commit drop;
-- Undoes a file whatever its size; what the last call says.
create function pg_temp.away(p_hash text) returns text language plpgsql as $f$
declare v text;
begin
  loop
    v := pg_temp.call('undo', p_hash);
    if v like 'ERR%' or (v::jsonb ->> 'in_use_count')::int > 0 or (v::jsonb ->> 'written')::int = 0 then return pg_temp.told(v); end if;
  end loop;
end $f$;
-- A customer: number, capacity, whether it stands, and every value.
create function pg_temp.customer(p_hash text, p_line int) returns text language sql volatile as $f$
  select concat_ws('|', m.member_number = (select k.value from kept k where k.name = m.id::text), m.customer_capacity, p.archived_at is null, p.company, p.first_name, p.last_name, p.vat_id, p.email, p.phone, p.city, p.country_code)
    from public.billing_parties p join public.members m on m.id = p.member_id where p.member_id = pg_temp.record(p_hash, p_line) $f$;
create function pg_temp.supplier(p_hash text, p_line int) returns text language sql volatile as $f$
  select concat_ws('|', s.supplier_number, s.name, s.tax_identifier, s.status) from public.suppliers s where s.id = pg_temp.record(p_hash, p_line) $f$;
create function pg_temp.item(p_hash text, p_line int) returns text language sql volatile as $f$
  select concat_ws('|', s.name, s.inventory_unit, s.price_cents, s.active, (select string_agg(c.code, ',') from public.item_codes c where c.item_id = s.id),
    (select l.code from public.stock_locations l where l.id = s.home_location_id)) from public.services s where s.id = pg_temp.record(p_hash, p_line) $f$;
create function pg_temp.records(p_hash text) returns text language sql volatile as $f$
  select string_agg(record_id::text, ',' order by line) from public.take_on_rows where batch_id = pg_temp.batch(p_hash) $f$;
-- How many customers, suppliers and items there are, and how many of them stand.
create function pg_temp.heads() returns text language sql volatile as $f$
  select concat_ws(', ', (select count(*) || '/' || count(*) filter (where archived_at is null) from public.billing_parties where workspace_id = pg_temp.u(101)),
    (select count(*) || '/' || count(*) filter (where status = 'active') from public.suppliers where workspace_id = pg_temp.u(101)),
    (select count(*) || '/' || count(*) filter (where active) from public.services where workspace_id = pg_temp.u(101))) $f$;

-- ── brought, taken back, brought again ───────────────────────────────────────────────────────────────────
do $$ begin
  perform pg_temp.bring('customers', 'a', pg_temp.rows('customers')); perform pg_temp.bring('suppliers', 'b', pg_temp.rows('suppliers'));
  perform pg_temp.bring('items', 'c', pg_temp.rows('items')); perform pg_temp.bring('stock', 'd', pg_temp.rows('stock'));
  insert into kept select id::text, member_number from public.members where workspace_id = pg_temp.u(101);
  insert into kept values ('a', pg_temp.records('a')), ('b', pg_temp.records('b')), ('c', pg_temp.records('c')), ('d', pg_temp.records('d')), ('goods', pg_temp.goods()),
    ('heads', pg_temp.heads()), ('C-1', pg_temp.customer('a', 1)), ('S-1', pg_temp.supplier('b', 1)), ('I-1', pg_temp.item('c', 1));
end $$;
select is((select string_agg(value, '; ' order by name collate "C") from kept where name in ('goods', 'heads', 'C-1', 'S-1', 'I-1')),
  't|business|t|Lemon SA|||FR40303265045|a@lemon.test||Lyon|FR; Tea|piece|450|t|TEA|MAIN; M-1|Mill|FR40303265045|active; Oil BACK 2.5 2000, Tea MAIN 14 1750; 3/3, 2/2, 3/3', 'the first time');
select is(concat_ws(', ', pg_temp.away('d'), pg_temp.away('c'), pg_temp.away('b'), pg_temp.away('a')),
  'undone 0 0 0 2 0 0 used 0, undone 0 0 0 3 0 0 used 0, undone 0 0 0 2 0 0 used 0, undone 0 0 0 3 0 0 used 0', 'all four files are taken back');
select is(pg_temp.heads(), '3/0, 2/0, 3/0', 'nothing is deleted, and nothing stands');
select is(pg_temp.told(pg_temp.stage('customers', 'a', pg_temp.rows('customers'))), 'staged 0 0 0 3 0 0', 'the same file brought again is open, its lines are to be checked');
select is(concat_ws(', ', pg_temp.bring('customers', 'a', pg_temp.rows('customers')), pg_temp.bring('suppliers', 'b', pg_temp.rows('suppliers')), pg_temp.bring('items', 'c', pg_temp.rows('items')), pg_temp.bring('stock', 'd', pg_temp.rows('stock'))),
  'applied 3 0 0 0 0 3, applied 2 0 0 0 0 2, applied 3 0 0 0 0 3, applied 2 0 0 0 0 2', 'and all four are written again');
select is(concat_ws(', ', pg_temp.records('a') = (select value from kept where name = 'a'), pg_temp.records('b') = (select value from kept where name = 'b'), pg_temp.records('c') = (select value from kept where name = 'c'), pg_temp.records('d') = (select value from kept where name = 'd')),
  't, t, t, f', 'the same customers, suppliers and items; an opening is a new movement');
select is(concat_ws('; ', pg_temp.customer('a', 1), pg_temp.item('c', 1), pg_temp.supplier('b', 1), pg_temp.goods(), pg_temp.heads()),
  (select string_agg(value, '; ' order by name collate "C") from kept where name in ('goods', 'heads', 'C-1', 'S-1', 'I-1')), 'with the same numbers, values, goods and costs, and nobody stands in the archive');
select is(concat_ws(', ', pg_temp.away('d'), pg_temp.bring('stock', 'd', pg_temp.rows('stock')), pg_temp.away('d'), pg_temp.away('c')),
  'undone 0 0 0 2 0 0 used 0, applied 2 0 0 0 0 2, undone 0 0 0 2 0 0 used 0, undone 0 0 0 3 0 0 used 0', 'stock may come and go several times: what was taken back is no use of the items');

-- ── a corrected file ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.away('a') || ', ' || pg_temp.away('b'), 'undone 0 0 0 3 0 0 used 0, undone 0 0 0 2 0 0 used 0', 'customers and suppliers are taken back too');
select is(pg_temp.told(pg_temp.stage('customers', '1', '[{"key": "C-1", "company": "Lime SA"}, {"key": "C-2", "company": "", "last_name": "Moreau", "email": "a@lemon.test"}, {"key": "C-4", "company": "Plum"}]'))
  || ', ' || pg_temp.told(pg_temp.call('check', '1')), 'staged 0 0 0 3 0 0, staged 3 0 0 0 3 0', 'a corrected file is another file');
select is((select string_agg(remarks::text, ' ' order by line) from public.take_on_rows where batch_id = pg_temp.batch('1')), '[] [] []', 'no line resembles somebody who was taken back');
select is(pg_temp.heads(), '3/0, 2/0, 3/0', 'the check brings nobody back');
select is(pg_temp.told(pg_temp.call('apply', '1')) || ' ' || pg_temp.heads(), 'applied 3 0 0 0 0 3 4/3, 2/0, 3/0', 'two customers come back, one is new, and the one the file leaves out stays in the archive');
select is(concat_ws('; ', pg_temp.customer('1', 1), pg_temp.customer('1', 2)), 't|t|Lime SA|||||||; t|t|||Moreau||a@lemon.test|||', 'with their numbers and the values of the new file: an empty column empties its field');
select is(pg_temp.bring('suppliers', '2', '[{"key": "S-1", "name": "Mill", "vat_id": "DE136695976", "number": "Q-1"}, {"key": "S-2", "name": "Quarry", "vat_id": "FR40303265045", "number": "M-1"}]'),
  'applied 2 0 0 0 0 2', 'VAT numbers and supplier numbers that were swapped go through');
select is(concat_ws('; ', pg_temp.supplier('2', 1), pg_temp.supplier('2', 2), pg_temp.records('2') = (select value from kept where name = 'b')), 'Q-1|Mill|DE136695976|active; M-1|Quarry|FR40303265045|active; t', 'on the same two suppliers');
select is(pg_temp.bring('items', '3', '[{"key": "I-1", "name": "Tea", "unit": "piece", "price": "5", "barcode": "CHAIR"}, {"key": "I-2", "name": "Chair", "unit": "piece", "barcode": "TEA"}, {"key": "I-3", "name": "Oil", "unit": "piece"}]'),
  'applied 3 0 0 0 0 3', 'so do barcodes that were swapped');
select is(concat_ws('; ', pg_temp.item('3', 1), pg_temp.item('3', 2), pg_temp.item('3', 3)), 'Tea|piece|500|t|CHAIR; Chair|piece|0|t|TEA; Oil|piece|0|t', 'with the new price, and without the home place the file no longer has');
select is((select concat_ws(' ', r.record_id = o.former_id, i.active, i.inventory_unit) from public.take_on_rows r, public.take_on_rows o join public.services i on i.id = o.former_id
            where r.batch_id = pg_temp.batch('3') and r.line = 3 and o.batch_id = pg_temp.batch('c') and o.line = 3), 'f f kg', 'an item that moved keeps its unit: another unit makes another item');
select is(concat_ws(', ', pg_temp.away('2'), pg_temp.bring('suppliers', '4', '[{"key": "X-1", "name": "New mill", "number": "Q-1"}, {"key": "X-2", "name": "New quarry", "number": "M-1", "vat_id": "DE136695976"}]')),
  'undone 0 0 0 2 0 0 used 0, applied 2 0 0 0 0 2', 'numbers go over to suppliers with other keys');
select is((select string_agg(concat_ws(' ', s.name, replace(s.supplier_number, left(s.id::text, 4), 'xxxx'), nullif(s.tax_identifier, ''), s.status), ', ' order by s.name collate "C") from public.suppliers s where s.workspace_id = pg_temp.u(101)),
  'Mill Q-1 xxxx archived, New mill Q-1 active, New quarry M-1 DE136695976 active, Quarry M-1 xxxx FR40303265045 archived', 'and those in the archive keep theirs with a mark, and what nobody asked for');
select is(pg_temp.bring('suppliers', '5', '[{"key": "S-1", "name": "Mill"}, {"key": "S-3", "name": "Third", "number": "Q-1"}]') || ': ' || pg_temp.supplier('5', 1), 'applied 1 1 0 0 0 1: 1|Mill||active',
  'a supplier who comes back without a number gets the next one, and a number somebody standing has is refused');

-- ── brought back by hand ─────────────────────────────────────────────────────────────────────────────────
do $$ begin
  perform pg_temp.away('1');
  perform pg_temp.run_as(1, format('select public.billing_customer_archive_v1(%L, %L, false, (select revision from public.billing_parties where member_id = %L))::text', pg_temp.u(101), split_part((select value from kept where name = 'a'), ',', 2), split_part((select value from kept where name = 'a'), ',', 2)));
end $$;
select is(pg_temp.bring('customers', '6', '[{"key": "C-2", "company": "Overwritten"}, {"key": "C-3", "company": "Plum"}]') || ' ' || pg_temp.record('6', 1) || ' ' || split_part(pg_temp.customer('6', 1), '|', 6),
  'applied 1 0 1 0 0 1 ' || split_part((select value from kept where name = 'a'), ',', 2) || ' ', 'a customer somebody brought back by hand is known, and stays as it is');

-- ── a barcode of something that was taken back ───────────────────────────────────────────────────────────
do $$ begin perform pg_temp.away('3'); end $$;
select is(pg_temp.bring('stock', '7', '[{"item": "TEA", "place": "MAIN", "quantity": "1"}, {"item": "I-1", "place": "MAIN", "quantity": "1"}]'), 'applied 0 2 0 0 0 0', 'goods are not put on an item that was taken back, by its key or by its barcode');

select is((select string_agg(concat_ws('/', refusal ->> 'field', refusal ->> 'reason'), ' ') from public.take_on_rows where batch_id = pg_temp.batch('7')), 'item/unknown item/unknown', 'nothing has that name any more');

-- ── the values ───────────────────────────────────────────────────────────────────────────────────────────
do $$ begin update public.take_on_batches set brought_at = now() - interval '40 days' where id = pg_temp.batch('b'); perform public.take_on_values_purge(); end $$;
select is((select count(data) from public.take_on_rows where batch_id = pg_temp.batch('b')) || ' ' || pg_temp.told(pg_temp.stage('suppliers', 'b', pg_temp.rows('suppliers'))) || ' ' || pg_temp.call('undo', 'b'),
  '0 staged 0 0 0 2 0 0 ERR DKG11 batch/nothing_written', 'a file whose values were emptied gets them back with its opening');
do $$ begin perform public.take_on_values_erase(pg_temp.u(101), split_part((select value from kept where name = 'a'), ',', 1)::uuid); end $$;
select is((select string_agg(b.sha256 || coalesce(r.data::text, '-') || coalesce(r.remarks::text, '-') || r.verdict, '' order by b.sha256 collate "C") from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
            where r.workspace_id = pg_temp.u(101) and r.key = 'C-1'), repeat('1', 64) || '--known' || repeat('a', 64) || '--known', 'of a customer who is erased no value is left, in no file that was taken back');

-- ── a take back that was not finished ────────────────────────────────────────────────────────────────────
insert into files select 'many', jsonb_agg(jsonb_build_object('key', 'M-' || n, 'name', 'Supplier ' || n) order by n) from generate_series(1, 210) n;
select is(concat_ws(', ', pg_temp.bring('suppliers', '8', pg_temp.rows('many')), pg_temp.undo('8'), pg_temp.told(pg_temp.stage('suppliers', '8', pg_temp.rows('many')))),
  'applied 210 0 0 0 0 210, undoing 10 0 0 200 0 10 used 0, staged 10 0 0 200 0 10', 'a file brought again in the middle of its take back is open: the lines that stand stay');
select is(pg_temp.bring('suppliers', '8', pg_temp.rows('many')), 'applied 210 0 0 0 0 210', 'and is written to its end');
select is((select count(*) || '/' || count(*) filter (where status = 'active') from public.suppliers where name like 'Supplier %'), '210/210', 'on the same suppliers');
select * from finish();
rollback;
