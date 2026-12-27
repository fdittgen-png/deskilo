-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Customers, suppliers, items and stock from files (1381): a file is staged once, its unknown columns are named, a line
-- that repeats an earlier one is refused; the check asks the real writer line by line and leaves nothing behind but the
-- verdicts; a key brought before is known; what resembles an existing record is a remark. Whoever may not write what a
-- file brings neither brings it nor reads it, an assistant never. Rolled back.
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
-- How many rows every table holds, and what every number series says: all but the three tables of the files themselves.
create function pg_temp.all_tables() returns jsonb language plpgsql as $f$
declare v jsonb := '{}'; t text; n bigint;
begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
             and c.relname not in ('take_on_batches', 'take_on_rows', 'take_on_row_remarks') order by c.relname collate "C" loop
    execute format('select count(*) from public.%I', t) into n;
    v := v || jsonb_build_object(t, n);
  end loop;
  return v || jsonb_build_object('series', (select jsonb_agg(to_jsonb(s) order by s.journal collate "C", s.workspace_id)
                                              from public.number_sequences s));
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'takeon' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Shop ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"purchases": true, "supplyExpenses": true, "stockManagement": true, "services": true, "customRoles": true, "invoicing": true, "billingCustomers": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 looks after its customers; 3 its purchases; 4 belongs to it without a right; 5 owns the other
-- business; 6 belongs to none
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(252), pg_temp.u(101), 'customers', array['manageBillingCustomers']),
  (pg_temp.u(253), pg_temp.u(101), 'buyer', array['managePurchases']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(250 + n), pg_temp.u(200 + n) from generate_series(2, 3) n;
-- the records the business has already
create temp table had (what text primary key, id uuid) on commit drop;
insert into had select 'customer', (pg_temp.run_as(1, format('select public.billing_customer_create_once(%L, %L::jsonb, %L)::text', pg_temp.u(101),
  '{"company": "Acme Ltd", "email": "Info@Acme.test"}', pg_temp.u(900)))::jsonb ->> 'id')::uuid;
insert into had select 'supplier', pg_temp.run_as(1, format('select public.save_supplier(%L, null, %L, %L, null, null, null, null, %L, %L, %L)::text',
  pg_temp.u(101), 'Paper Mill', 'FR40303265045', 'FR', 'mill@paper.test', 'L-1'))::uuid;

-- ── the columns ──
select is(pg_temp.run_as(1, $$select array_to_string(public.take_on_columns_v1('customers'), ' ')$$),
  'key company courtesy first_name last_name vat_id legal_id email phone street postal_code city subdivision country_code capacity', 'the columns of customers');
select is(pg_temp.run_as(1, $$select array_to_string(public.take_on_columns_v1('suppliers'), ' ')$$),
  'key name vat_id number contact street postal_code city subdivision country_code', 'the columns of suppliers');
select is(pg_temp.run_as(1, $$select array_to_string(public.take_on_columns_v1('items'), ' ') || ' | ' || array_to_string(public.take_on_columns_v1('stock'), ' ')$$),
  'key name unit price vat_rate barcode home_place | item place quantity unit unit_cost lot', 'the columns of items and of stock');
select is(pg_temp.run_as(1, $$select public.take_on_columns_v1('members')::text$$), 'ERR DKG11 kind/unknown', 'no other kind has columns');

-- ── a file is staged ──
create temp table files (name text primary key, rows jsonb) on commit drop;
insert into files values
('customers', '[{"key": "C-1", "company": "ACME, Ltd.", "vat_id": "FR 40 303 265 045", "email": "new@acme.test", "city": "Paris", "country_code": "FR"},
  {"key": " C-2 ", "first_name": "Ada", "last_name": "Byron", "email": "info@acme.TEST", "capacity": "consumer"},
  {"key": "C-3", "email": "nobody@name.test"},
  {"key": "C-1", "company": "Another"},
  {"key": "", "company": "Without a key"},
  {"key": "C-6", "company": "Same number", "vat_id": "fr40303265045"},
  {"key": "C-7", "company": "Capacity", "capacity": "firm"},
  {"key": "C-8", "company": "No number", "vat_id": "n/a"},
  {"key": "C-9", "company": "No number either", "vat_id": "n/a"}]'),
('suppliers', '[{"key": "S-1", "name": "Ink & Co", "vat_id": "", "number": "L-7", "contact": "MILL@paper.test"},
  {"key": "S-2", "name": "  "},
  {"key": "S-3", "name": "Paper  mill", "vat_id": "FR 40303265045"},
  {"key": "S-4", "name": "Number twice", "number": "L-7"},
  {"key": "S-5", "name": "Number taken", "number": "L-1"}]'),
('items', '[{"key": "A", "name": "Tea", "barcode": "40170725"}, {"key": "B", "name": "Coffee", "barcode": "40170725"}]'),
('stock', '[{"item": "A", "place": "MAIN", "quantity": "2"}, {"item": "A", "place": "BACK", "quantity": "2"},
  {"item": "A", "place": "MAIN", "quantity": "3"}, {"item": "", "place": "MAIN", "quantity": "3"}]');
select is(pg_temp.brief(pg_temp.stage(1, 1, 'customers', 'a', (select rows from files where name = 'customers'))), '9 0 3 0 6',
  'nine lines are staged, three of them refused by the file itself');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 4), 'refused DKG11 key repeated 1', 'a key that repeats is refused and names the first line');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 5), 'refused DKG11 key missing', 'a line needs a key');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 6), 'refused DKG11 vat_id repeated 1', 'a VAT number repeats however it is written');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 9), 'open', 'a word in place of a VAT number is none that repeats');
select is((select key from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a') and line = 2), 'C-2', 'a key is kept without the spaces around it');
select is((select concat_ws(' ', file_name, state, created_by_user = pg_temp.u(1), created_datetime is not null) from public.take_on_batches where id = pg_temp.batch('customers', 'a')),
  'file.csv staged t t', 'the file says its name, its state, who brought it and when');
select is((pg_temp.stage(2, 2, 'customers', 'a', '[{"key": "other"}]', p_name => 'copy.csv')::jsonb ->> 'batch_id')::uuid, pg_temp.batch('customers', 'a'),
  'the same file again answers the same batch, also to another person');
select is((select count(*) from public.take_on_rows where workspace_id = pg_temp.u(101)), 9::bigint, 'and writes no second line');
select is(pg_temp.stage(1, 1, 'customers', 'a', (select rows from files where name = 'customers'))::jsonb ->> 'replayed', 'true', 'the same request again is answered as done');
select is(pg_temp.stage(1, 1, 'customers', 'b', '[{"key": "x"}]'), 'ERR DKG30', 'the same request with another file is refused');
select is(pg_temp.stage(1, 3, 'customers', 'b', '[{"key": "1", "Telefon": "x"}, {"key": "2", "Firma": "y", "city": "z"}]'),
  'ERR DKG11 rows/unknown_columns ["Firma", "Telefon"]', 'unknown columns refuse the file, all named at once');
select is(pg_temp.stage(1, 3, 'customers', 'b', '[]'), 'ERR DKG11 rows/empty', 'a file without lines is refused');
select is(pg_temp.stage(1, 3, 'customers', 'b', '[{"key": "1"}, {"key": 2}]'), 'ERR DKG11 rows/malformed', 'a value that is not a text is refused');
select is(pg_temp.stage(1, 3, 'customers', 'b', '[{"key": "1"}, "two"]'), 'ERR DKG11 rows/malformed', 'a line that is no line is refused');
select is(pg_temp.stage(1, 3, 'members', 'b', '[{"key": "1"}]'), 'ERR DKG11 kind/unknown', 'no file brings members');
select is(pg_temp.stage(1, 3, 'customers', 'z', '[{"key": "1"}]'), 'ERR DKG11 sha256/malformed', 'the fingerprint is a SHA-256');
select is(pg_temp.stage(1, 3, 'customers', 'b', '[{"key": "1"}]', p_name => ' '), 'ERR DKG11 file_name/malformed', 'the file has a name');
select is(pg_temp.batch('customers', 'b'), null, 'a file that is refused leaves nothing');
select is(pg_temp.brief(pg_temp.stage(1, 4, 'customers', 'c', jsonb_build_array(jsonb_build_object('key', repeat('k', 101), 'company', 'Long'),
  jsonb_build_object('key', repeat('k', 100), 'company', 'Fits')))), '2 0 1 0 1', 'a key has at most 100 characters');

-- ── the check ──
create temp table traces (name text primary key, held jsonb) on commit drop;
insert into traces select 'before', pg_temp.all_tables();
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'a'))), '9 4 5 0 0', 'every line has its verdict');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 1), 'accepted', 'a customer the writer takes is accepted');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 3), 'refused DKU03', 'the refusal of the writer is kept with its code');
select is((select refusal ->> 'message' from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a') and line = 3),
  'a billing customer needs a name or a company', 'and with its words');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 7), 'refused DKG11 capacity unknown', 'a capacity the writer does not know is refused');
select is((select remarks from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a') and line = 1),
  (select jsonb_build_array(jsonb_build_object('alike', 'name', 'record_id', id, 'kind', 'customer', 'strength', 'name_only', 'relation', 'same')) from had where what = 'customer'), 'a name like an existing one is a remark with its record');
select is((select remarks from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a') and line = 2),
  (select jsonb_build_array(jsonb_build_object('alike', 'email', 'record_id', id, 'kind', 'customer', 'strength', 'probably', 'relation', 'works_for')) from had where what = 'customer'), 'so is an e-mail address');
select is(pg_temp.verdict(pg_temp.batch('customers', 'a'), 2), 'accepted', 'a remark refuses nothing');
select is((select count(*) from public.take_on_rows where batch_id = pg_temp.batch('customers', 'a') and record_id is not null), 0::bigint, 'the check makes no record');
select is(pg_temp.brief(pg_temp.stage(3, 5, 'suppliers', 'a', (select rows from files where name = 'suppliers'))), '5 0 1 0 4', 'whoever buys brings the suppliers');
insert into traces select 'staged', pg_temp.all_tables();
select is(pg_temp.brief(pg_temp.checks(3, pg_temp.batch('suppliers', 'a'))), '5 1 4 0 0', 'every supplier has its verdict');
select is(pg_temp.verdict(pg_temp.batch('suppliers', 'a'), 1), 'accepted', 'a supplier the writer takes is accepted');
select is((select refusal from public.take_on_rows where batch_id = pg_temp.batch('suppliers', 'a') and line = 2),
  '{"code": "P0001", "message": "a supplier needs a name of 1-300 characters"}', 'a refusal without a field is kept as it comes');
select is((select refusal ->> 'message' from public.take_on_rows where batch_id = pg_temp.batch('suppliers', 'a') and line = 3),
  'another supplier already has this tax identifier', 'a VAT number of an existing supplier is refused by the writer');
select is(pg_temp.verdict(pg_temp.batch('suppliers', 'a'), 4), 'refused DKG11 number repeated 1', 'a supplier number that repeats names the first line');
select is((select refusal ->> 'message' from public.take_on_rows where batch_id = pg_temp.batch('suppliers', 'a') and line = 5),
  'this supplier number is already used', 'a number of an existing supplier is refused by the writer');
select is((select string_agg((x ->> 'alike') || ' ' || ((x ->> 'record_id')::uuid = (select id from had where what = 'supplier'))::text, ',' order by r.line)
  from public.take_on_rows r, jsonb_array_elements(r.remarks) x where r.batch_id = pg_temp.batch('suppliers', 'a')), 'email true,vat_id true', 'suppliers have their remarks too');
select is((select held from traces where name = 'staged'), pg_temp.all_tables(), 'the check of the suppliers leaves no trace in any table and any number series');
select is((select held - 'command_request' from traces where name = 'before'), pg_temp.all_tables() - 'command_request', 'nor does the check of the customers');
select is((select (held ->> 'command_request')::int + 1 from traces where name = 'before'), (pg_temp.all_tables() ->> 'command_request')::int, 'only the staging of a file is a request that stays');

do $d$ begin
  perform pg_temp.stage(1, 11, 'suppliers', 'c', jsonb_build_array(jsonb_build_object('key', 'S-9', 'name', 'Secret Ltd', 'city', repeat('x', 101))));
  perform pg_temp.checks(1, pg_temp.batch('suppliers', 'c'));
end $d$;
select is((select concat_ws(' ', verdict, refusal ->> 'code', refusal::text like '%Secret%') from public.take_on_rows where batch_id = pg_temp.batch('suppliers', 'c')),
  'refused 23514 f', 'a value the table itself does not take is refused, and the refusal repeats nothing of the record');

-- ── 100 lines a call ──
select is(pg_temp.brief(pg_temp.stage(1, 6, 'customers', 'd', (select jsonb_agg(jsonb_build_object('key', 'N' || n, 'company', 'Company ' || n) order by n) from generate_series(1, 201) n))),
  '201 0 0 0 201', 'a longer file is staged');
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'd'))), '201 100 0 0 101', 'one call checks 100 lines and says how many are left');
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'd'))), '201 200 0 0 1', 'the next call the 100 after them');
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'd'))), '201 201 0 0 0', 'and one more the rest');
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'd'))), '201 201 0 0 0', 'a call with nothing left changes nothing');

-- ── a key brought before (the record is noted by hand; 1381_take_on_write.sql writes one) ──
update public.take_on_rows set record_id = (select id from had where what = 'customer'), applied_at = now()
 where batch_id = pg_temp.batch('customers', 'a') and line = 1;
do $d$ begin perform pg_temp.stage(1, 7, 'customers', 'e', '[{"key": "C-1", "company": "Acme again"}, {"key": "C-2", "company": "Never written"}]'); end $d$;
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'e'))), '2 1 0 1 0', 'a key brought before is known, one that was only checked is not');
select is((select record_id from public.take_on_rows where batch_id = pg_temp.batch('customers', 'e') and line = 1), (select id from had where what = 'customer'), 'the known line names its record');
do $$ begin perform pg_temp.run_as(1, format('select public.take_on_undo_v1(%L, %L)::text', pg_temp.u(101), pg_temp.batch('customers', 'a'))); end $$;
do $d$ begin perform pg_temp.stage(1, 8, 'customers', 'f', '[{"key": "C-1", "company": "Acme anew"}]'); end $d$;
select is(pg_temp.brief(pg_temp.checks(1, pg_temp.batch('customers', 'f'))), '1 1 0 0 0', 'a key of a file taken back is not known');

-- ── items and stock ──
select is(pg_temp.brief(pg_temp.stage(1, 9, 'items', 'a', (select rows from files where name = 'items'))), '2 0 1 0 1', 'a barcode that repeats is refused');
select is(pg_temp.brief(pg_temp.stage(1, 10, 'stock', 'a', (select rows from files where name = 'stock'))), '4 0 2 0 2', 'the same item at the same place is refused, at another place it is not');
do $d$ begin perform pg_temp.checks(1, pg_temp.batch('items', 'a')); perform pg_temp.checks(1, pg_temp.batch('stock', 'a')); end $d$;
select is(pg_temp.verdict(pg_temp.batch('items', 'a'), 1), 'refused DKG11 inventory_unit unit_unknown', 'an item is tried by its writer');
select is(pg_temp.verdict(pg_temp.batch('stock', 'a'), 1), 'refused DKG11 item unknown', 'and stock needs an item that was written before');

-- ── a line says where it stands in the person's own table ──
do $d$ begin perform pg_temp.stage(1, 12, 'customers', '8', '[{"line": "4", "key": "N-1", "company": "x"}, {"line": "7", "key": "N-1", "company": "y"}]'); end $d$;
select is((select string_agg(concat_ws(' ', line, refusal ->> 'line', data::text), ', ' order by line) from public.take_on_rows where batch_id = pg_temp.batch('customers', '8')),
  '4 {"key": "N-1", "company": "x"}, 7 4 {"key": "N-1", "company": "y"}', 'a line keeps the number it has there, a refusal names the other line by it, and the values do not repeat it');
select is(pg_temp.stage(1, 13, 'customers', '7', '[{"line": "4", "key": "1"}, {"line": "4", "key": "2"}]') || ', ' || pg_temp.stage(1, 13, 'customers', '7', '[{"line": "4", "key": "1"}, {"line": "3", "key": "2"}]'),
  'ERR DKG11 rows/malformed, ERR DKG11 rows/malformed', 'each number is above the one before');
select is(pg_temp.stage(1, 13, 'customers', '7', '[{"line": "4", "key": "1"}, {"key": "2"}]') || ', ' || pg_temp.stage(1, 13, 'customers', '7', '[{"key": "1"}, {"line": "4", "key": "2"}]'),
  'ERR DKG11 rows/malformed, ERR DKG11 rows/malformed', 'every line has a number or none has');
select is(pg_temp.stage(1, 13, 'customers', '7', '[{"line": "0", "key": "1"}]') || ', ' || pg_temp.stage(1, 13, 'customers', '7', '[{"line": "B4", "key": "1"}]')
  || ', ' || pg_temp.stage(1, 13, 'customers', '7', '[{"line": "10000000", "key": "1"}]'), 'ERR DKG11 rows/malformed, ERR DKG11 rows/malformed, ERR DKG11 rows/malformed', 'and it is a number a table can have');

-- ── who may ──
select is(pg_temp.stage(2, 20, 'suppliers', 'b', '[{"key": "1", "name": "x"}]') || ', ' || pg_temp.stage(3, 20, 'customers', 'b', '[{"key": "1", "company": "x"}]')
  || ', ' || pg_temp.stage(4, 20, 'items', 'b', '[{"key": "1", "name": "x"}]') || ', ' || pg_temp.stage(6, 20, 'stock', 'b', '[{"item": "1"}]'),
  'ERR DKN01, ERR DKN01, ERR DKN01, ERR DKN01', 'a kind is brought by whoever may write it, and by nobody else');
select is(pg_temp.stage(1, 20, 'suppliers', 'b', '[{"key": "1", "name": "x"}]', p_delegated => true) || ', ' || pg_temp.checks(1, pg_temp.batch('suppliers', 'a'), p_delegated => true)
  || ', ' || pg_temp.run_as(1, $$select public.take_on_columns_v1('items')::text$$, true), 'ERR DKU02, ERR DKU02, ERR DKU02', 'an assistant does none of it');
select is(pg_temp.checks(4, pg_temp.batch('customers', 'c')) || ', ' || pg_temp.checks(6, pg_temp.batch('customers', 'c')) || ', ' || pg_temp.checks(5, pg_temp.batch('customers', 'c'))
  || ', ' || pg_temp.checks(5, pg_temp.batch('customers', 'c'), 102), 'ERR DKN01, ERR DKN01, ERR DKN01, ERR DKG11 batch/unknown', 'nor does anyone check a file of another business');
select is(pg_temp.stage(4, 24, 'members', '6', '[{"key": "1"}]') || ', ' || pg_temp.checks(4, pg_temp.u(999)) || ', ' || pg_temp.checks(1, pg_temp.u(999)),
  'ERR DKN01, ERR DKN01, ERR DKG11 batch/unknown', 'whoever may bring nothing is told so before a kind or a file is said to be unknown');
do $d$ begin perform pg_temp.stage(2, 21, 'customers', '1', '[{"key": "1", "company": "x", "capacity": "business"}, {"key": "2", "company": "y"}]'); end $d$;
do $d$ begin perform pg_temp.checks(2, pg_temp.batch('customers', '1')); end $d$;
select is(pg_temp.verdict(pg_temp.batch('customers', '1'), 1) || ', ' || pg_temp.verdict(pg_temp.batch('customers', '1'), 2), 'refused DKN01, accepted',
  'a capacity needs the right the writer asks for, the other lines go on');
select is(array_to_string(array(select pg_temp.run_as(n, $$select concat_ws(' ', (select string_agg(distinct kind, '+' order by kind) from public.take_on_batches),
    (select count(*) > 0 from public.take_on_rows))$$) from unnest(array[1, 2, 3, 4, 5, 6]) n), ', '),
  'customers+items+stock+suppliers t, customers t, suppliers t, f, f, f', 'a file is read by whoever may write what it brings');
select is(pg_temp.run_as(1, 'select concat_ws('' '', (select count(*) from public.take_on_batches), (select count(*) from public.take_on_rows))', true), '0 0', 'an assistant reads none');
select is(pg_temp.run_as(1, format('insert into public.take_on_batches (workspace_id, kind, file_name, sha256) values (%L, %L, %L, %L) returning id::text', pg_temp.u(101), 'items', 'x', repeat('9', 64)))
  || ', ' || pg_temp.run_as(1, 'update public.take_on_rows set verdict = null returning id::text') || ', ' || pg_temp.run_as(1, 'delete from public.take_on_batches returning id::text'),
  'ERR 42501, ERR 42501, ERR 42501', 'no client writes a file or a line');
select is((select string_agg(p.proname, ' ' order by p.proname collate "C") from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'take\_on\_%'
    and has_function_privilege('authenticated', p.oid, 'execute')), 'take_on_apply_v1 take_on_check_v1 take_on_columns_v1 take_on_lines_v1 take_on_may take_on_remarked_v1 take_on_stage_v1 take_on_undo_v1', 'the rest is internal');
select is((select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'take\_on\_%' and has_function_privilege('anon', p.oid, 'execute')), 0::bigint, 'nobody calls any of it without signing in');

-- ── the two settings, and the end ──
select is((select string_agg(concat_ws(' ', key, default_value, min_value::int, max_value::int), ', ' order by key collate "C") from public.setting_definitions where key like 'take\_on.%'),
  'take_on.keep_days 30 1 90, take_on.max_bytes 10000000 100000 50000000, take_on.max_rows 10000 1 50000', 'the size and the lines of a file and the days of its values have their limits');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'take_on.max_rows', '1'::jsonb);
select is(pg_temp.stage(1, 22, 'customers', '2', '[{"key": "1", "company": "x"}, {"key": "2", "company": "y"}]'), 'ERR DKG11 rows/too_many', 'a file longer than the setting allows is refused as a whole');
do $d$ begin perform pg_temp.stage(5, 23, 'customers', 'a', '[{"key": "C-1", "company": "Elsewhere"}]', 102); end $d$;
select is(pg_temp.brief(pg_temp.checks(5, pg_temp.batch('customers', 'a', 102), 102)), '1 1 0 0 0', 'the same file and key in another business is a file of its own');
alter table public.members disable trigger members_protect_last_owner;  -- the business goes with its last owner
delete from public.workspaces where id = pg_temp.u(102);
select is((select count(*) from public.take_on_rows where workspace_id = pg_temp.u(102)), 0::bigint, 'the files go with their business');

select * from finish();
rollback;
