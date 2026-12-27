-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A file is taken back (1382): every kind through its own command, 200 lines a call, nothing twice; as long as a record of
-- it is in use nothing changes and the answer says which and by what, also for a table nobody has thought of; a record
-- that comes into use between two calls stops it, and both ways on work; who may not and what may not is refused. Rolled back.
begin;
select plan(48);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1382%s', lpad(n::text, 8, '0'))::uuid $f$;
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
create function pg_temp.batch(p_hash text) returns uuid language sql stable as $f$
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
create function pg_temp.record(p_hash text, p_line int) returns uuid language sql stable as $f$
  select record_id from public.take_on_rows where batch_id = pg_temp.batch(p_hash) and line = p_line $f$;
-- The goods there are: item, place, quantity and what they cost, whatever their lots are called.
create function pg_temp.goods() returns text language sql stable as $f$
  select string_agg(concat_ws(' ', x.name, x.code, trim_scale(x.quantity), x.cost), ', ' order by x.name collate "C", x.code collate "C")
    from (select s.name, l.code, sum(b.quantity) quantity, trim_scale(round(sum(b.quantity * t.total_cost_minor / t.quantity_received), 2)) cost
            from public.stock_balances b join public.services s on s.id = b.item_id join public.stock_locations l on l.id = b.location_id
            join public.stock_lots t on t.id = b.lot_id
           where b.workspace_id = pg_temp.u(101) and b.quantity > 0 and not public.stock_place_is_virtual(l.id) group by s.name, l.code) x $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'takeundo' || n || '@deskilo.test', '', now(), now(), now()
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

-- Lets a row of a table point to a record, and nothing else: what the table asks of its own rows is lifted for this test,
-- its foreign keys stay. p_more holds further columns.
create function pg_temp.point(p_table text, p_column text, p_id uuid, p_more jsonb default '{}') returns void language plpgsql as $f$
declare v text; v_all jsonb := p_more;
begin
  if exists (select 1 from pg_attribute where attrelid = ('public.' || p_table)::regclass and attname = 'id' and atttypid = 'uuid'::regtype) then
    v_all := jsonb_build_object('id', gen_random_uuid()) || p_more;
  end if;
  set constraints all immediate;
  execute format('alter table public.%I disable trigger user', p_table);
  for v in select conname from pg_constraint where conrelid = ('public.' || p_table)::regclass and contype = 'c' loop
    execute format('alter table public.%I drop constraint %I', p_table, v);
  end loop;
  for v in select a.attname from pg_attribute a where a.attrelid = ('public.' || p_table)::regclass and a.attnum > 0 and a.attnotnull and not a.attisdropped
             and a.attidentity = '' and a.attnum <> all (coalesce((select i.indkey::int2[] from pg_index i where i.indrelid = a.attrelid and i.indisprimary), '{}')) loop
    execute format('alter table public.%I alter column %I drop not null', p_table, v);
  end loop;
  if p_column is not null then v_all := v_all || jsonb_build_object(p_column, p_id); end if;
  if exists (select 1 from pg_attribute where attrelid = ('public.' || p_table)::regclass and attname = 'workspace_id') then
    v_all := v_all || jsonb_build_object('workspace_id', pg_temp.u(101));
  end if;
  execute format('insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)', p_table,
    (select string_agg(quote_ident(k), ', ') from jsonb_object_keys(v_all) k)) using v_all;
end $f$;
-- What the answer says of a line's record once a row of each named table ("table.column") points to it, one after the other.
-- Every row goes again, and the file must not have changed: a table after which it did is marked.
create function pg_temp.words(p_hash text, p_line int, p_places text[]) returns text language plpgsql as $f$
declare p text; v text; v_said text[]; v_id uuid := pg_temp.record(p_hash, p_line);
begin
  foreach p in array p_places loop
    perform pg_temp.point(split_part(p, '.', 1), split_part(p, '.', 2), v_id);
    v := pg_temp.call('undo', p_hash);
    v_said := v_said || concat_ws(' ', pg_temp.used(v), case when v not like '%"state": "applied"%' or pg_temp.record(p_hash, p_line) is distinct from v_id then 'CHANGED' end);
    execute format('delete from public.%I where %I = $1', split_part(p, '.', 1), split_part(p, '.', 2)) using v_id;
  end loop;
  return array_to_string(v_said, ', ');
end $f$;
-- The same for an item that only the lines of a document name.
create function pg_temp.named(p_hash text, p_line int, p_table text, p_lines text) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.point(p_table, null, null, jsonb_build_object('lines', replace(p_lines, 'ITEM', pg_temp.record(p_hash, p_line)::text)::jsonb));
  v := pg_temp.call('undo', p_hash);
  execute format('delete from public.%I where workspace_id = $1', p_table) using pg_temp.u(101);
  return pg_temp.used(v);
end $f$;
-- Everything a take back may change, but the files themselves.
create function pg_temp.world() returns text language sql stable as $f$
  select md5(concat_ws('|', (select string_agg(p::text, ',' order by p.member_id) from public.billing_parties p where p.workspace_id = pg_temp.u(101)),
    (select string_agg(s::text, ',' order by s.id) from public.suppliers s where s.workspace_id = pg_temp.u(101)),
    (select string_agg(s::text, ',' order by s.id) from public.services s where s.workspace_id = pg_temp.u(101)),
    (select string_agg(m.id::text, ',' order by m.id) from public.stock_movements m where m.workspace_id = pg_temp.u(101)),
    (select string_agg(r::text, ',' order by r.id) from public.take_on_rows r where r.workspace_id = pg_temp.u(101)))) $f$;
-- Whether the records of a file's lines are in the archive or switched off, one letter per line; a record that is gone is "-".
create function pg_temp.away(p_kind text, p_hash text) returns text language sql volatile as $f$
  select string_agg(case when s.id is null then '-' when s.archived then 'a' else 'n' end, '' order by r.line)
    from public.take_on_rows r left join public.take_on_standing(p_kind, (select array_agg(coalesce(x.record_id, x.former_id)) from public.take_on_rows x
                                                                           where x.batch_id = pg_temp.batch(p_hash))) s on s.id = coalesce(r.record_id, r.former_id)
   where r.batch_id = pg_temp.batch(p_hash) $f$;
create temp table kept (name text primary key, value text) on commit drop;

-- ── brought ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.bring('customers', 'a', pg_temp.rows('customers')), 'applied 3 0 0 0 0 3', 'three customers are written, and the answer says that three records stand');
select is(pg_temp.bring('suppliers', 'b', pg_temp.rows('suppliers')), 'applied 2 0 0 0 0 2', 'two suppliers');
select is(pg_temp.bring('items', 'c', pg_temp.rows('items')), 'applied 3 0 0 0 0 3', 'three items');
select is(pg_temp.bring('stock', 'd', pg_temp.rows('stock')), 'applied 2 0 0 0 0 2', 'and two openings');
select is(pg_temp.goods(), 'Oil BACK 2.5 2000, Tea MAIN 14 1750', 'the goods stand with what they cost');

-- ── in use ───────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('world', pg_temp.world());
select is(pg_temp.told(pg_temp.call('undo', 'c')) || ': ' || pg_temp.used(pg_temp.call('undo', 'c')), 'applied 3 0 0 0 0 3 used 2: 1 I-1 ["stock"], 3 I-3 ["stock"]',
  'items with an opening of a stock file that stands are in use: the answer names line, key and word');
select is(pg_temp.words('a', 1, array['invoices.member_id', 'standalone_invoice_drafts.subject_member_id', 'customer_quotes.subject_member_id',
    'customer_orders.subject_member_id', 'reservations.member_id', 'session_bookings.member_id', 'ledger_entries.member_id', 'payment_intents.member_id',
    'expense_schedules.member_id', 'freelance_projects.customer', 'member_notes.to_member_id']),
  '1 C-1 ["invoice"], 1 C-1 ["invoice"], 1 C-1 ["quote"], 1 C-1 ["order"], 1 C-1 ["booking"], 1 C-1 ["booking"], 1 C-1 ["payment"], 1 C-1 ["payment"], 1 C-1 ["purchase"], 1 C-1 ["project"], 1 C-1 ["other"]',
  'a customer is in use by an invoice, a quote, an order, a booking, a payment, a purchase, a project or anything else');
select is(pg_temp.words('b', 2, array['purchase_documents.supplier_id', 'purchase_orders.supplier_id', 'outgoing_payments.payee_supplier_id',
    'session_fee_statements.supplier_id', 'party_links.supplier_id']),
  '2 S-2 ["purchase"], 2 S-2 ["purchase"], 2 S-2 ["payment"], 2 S-2 ["booking"], 2 S-2 ["other"]', 'a supplier by a bill, an order, a payment, the fees of a teacher or anything else');
select is(pg_temp.words('c', 2, array['purchase_order_lines.service_id', 'counter_receipt_lines.item_id', 'sessions.service_id', 'stock_tags.item_id', 'item_groups.deposit_item_id']),
  '1 I-1 ["stock"], 2 I-2 ["purchase"], 3 I-3 ["stock"], 1 I-1 ["stock"], 2 I-2 ["payment"], 3 I-3 ["stock"], 1 I-1 ["stock"], 2 I-2 ["booking"], 3 I-3 ["stock"], '
  || '1 I-1 ["stock"], 2 I-2 ["stock"], 3 I-3 ["stock"], 1 I-1 ["stock"], 2 I-2 ["other"], 3 I-3 ["stock"]', 'an item by an order, a till receipt, a class, a label or anything else');
select is(pg_temp.named('c', 2, 'customer_quote_revisions', '[{"description": "x"}, {"supply": "goods", "item_id": "ITEM"}]'), '1 I-1 ["stock"], 2 I-2 ["quote"], 3 I-3 ["stock"]', 'by a line of a quote, which names it without a key');
select is(pg_temp.named('c', 2, 'customer_order_revisions', '[{"supply": "general", "service_id": "ITEM"}]'), '1 I-1 ["stock"], 2 I-2 ["order"], 3 I-3 ["stock"]', 'by a line of an order');
select is(pg_temp.named('c', 2, 'standalone_invoice_drafts', '[{"item_id": "ITEM"}]'), '1 I-1 ["stock"], 2 I-2 ["invoice"], 3 I-3 ["stock"]', 'by a line of a draft');
select is(pg_temp.named('c', 1, 'invoices', '[{"kind": "goods", "stock": {"item_id": "ITEM"}}, {"commercial": {"service_id": "ITEM"}}]'), '1 I-1 ["invoice", "stock"], 3 I-3 ["stock"]', 'and by a line of an invoice, however deep: every word once, in the order of the alphabet');

-- a table of tomorrow
create table public.take_on_tomorrow (id int primary key, who uuid references public.members(id), whence uuid references public.suppliers(id), what uuid references public.services(id));
insert into public.take_on_tomorrow select 1, pg_temp.record('a', 2), pg_temp.record('b', 1), pg_temp.record('c', 2);
select is(concat_ws('; ', pg_temp.used(pg_temp.call('undo', 'a')), pg_temp.used(pg_temp.call('undo', 'b')), pg_temp.used(pg_temp.call('undo', 'c'))),
  '2 C-2 ["other"]; 1 S-1 ["other"]; 1 I-1 ["stock"], 2 I-2 ["other"], 3 I-3 ["stock"]', 'a foreign key nobody has named counts as a use');
drop table public.take_on_tomorrow;
select is((select string_agg(k || ' ' || t, ', ') from unnest(array['customers', 'suppliers', 'items', 'stock']) k, unnest(public.take_on_describing(k)) t
            where to_regclass('public.' || t) is null), null, 'the tables that are left out all exist');

select is(pg_temp.words('d', 1, array['stock_reversals.source_movement_id']), '1 ["I-1", "MAIN"] ["stock"]', 'an opening is in use by what refers to its movement');
do $$ begin perform pg_temp.point('stock_transfer_lines', 'lot_id', (select lot_id from public.stock_movements where id = pg_temp.record('d', 2))); end $$;
select is(pg_temp.used(pg_temp.call('undo', 'd')), '2 ["I-3", "BACK"] ["stock"]', 'and by what refers to its lot');
delete from public.stock_transfer_lines where workspace_id = pg_temp.u(101);
select is(pg_temp.world(), (select value from kept where name = 'world'), 'after all these questions nothing has changed, not one record and not one line');
-- a lamp is sold out of its opening
select is(pg_temp.bring('items', '6', '[{"key": "I-7", "name": "Lamp", "unit": "piece"}]') || ', ' || pg_temp.bring('stock', '5', '[{"item": "I-7", "place": "BACK", "quantity": "3", "unit_cost": "10"}]'),
  'applied 1 0 0 0 0 1, applied 1 0 0 0 0 1', 'three lamps are brought');
do $$ begin perform pg_temp.point('invoices', null, null, jsonb_build_object('id', pg_temp.u(501))); end $$;
insert into kept values ('sold', (select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L, null, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(),
  (select jsonb_build_array(jsonb_build_object('item_id', m.item_id, 'quantity', '1', 'from', m.to_location_id, 'to', public.stock_place(pg_temp.u(101), 'customer'), 'lot_id', m.lot_id))
     from public.stock_movements m where m.id = pg_temp.record('5', 1)), 'sale', jsonb_build_object('invoice_id', pg_temp.u(501))))));
select is(pg_temp.told(pg_temp.call('undo', '5')) || ': ' || pg_temp.used(pg_temp.call('undo', '5')), 'applied 1 0 0 0 0 1 used 1: 1 ["I-7", "BACK"] ["stock"]',
  'an opening of which one piece was sold is in use');
select is(pg_temp.goods(), 'Lamp BACK 2 2000, Oil BACK 2.5 2000, Tea MAIN 14 1750', 'and its goods stay');

-- ── refused ──────────────────────────────────────────────────────────────────────────────────────────────
select is(concat_ws(', ', pg_temp.call('undo', 'a', 4), pg_temp.call('undo', 'a', 6), pg_temp.call('undo', 'a', 1, 101, true), pg_temp.call('undo', 'b', 2), pg_temp.call('undo', 'a', 5)),
  'ERR DKN01, ERR DKN01, ERR DKU02, ERR DKN01, ERR DKN01', 'without the right, a stranger, an assistant, with the right for another kind, or from another business: nobody takes a file back');
select is(concat_ws(', ', pg_temp.call('undo', 'a', 5, 102), pg_temp.call('undo', 'f')), 'ERR DKG11 batch/unknown, ERR DKG11 batch/unknown', 'a file of another business is not known there, nor is one nobody brought');
do $$ begin perform pg_temp.stage('customers', 'e', '[{"key": "E-1", "company": "Only staged"}]'); end $$;
select is(pg_temp.call('undo', 'e'), 'ERR DKG11 batch/nothing_written', 'a file of which nothing was written is not taken back');
delete from public.take_on_batches where id = pg_temp.batch('e');

-- ── taken back ───────────────────────────────────────────────────────────────────────────────────────────
-- a second stock file and a second customer file name what stands
select is(pg_temp.bring('customers', '1', '[{"key": "C-1", "company": "Lemon again"}, {"key": "C-9", "company": "Nine"}]') || ', ' || pg_temp.bring('stock', '2', '[{"item": "I-1", "place": "MAIN", "quantity": "7"}]'),
  'applied 1 0 1 0 0 1, applied 0 0 1 0 0 0', 'keys that were brought before are known');
select is(pg_temp.undo('d'), 'undone 0 0 0 2 0 0 used 0', 'the stock file is taken back, and its lines are open');
select is((select string_agg(concat_ws(' ', trim_scale(m.quantity), f.kind, t.kind, m.reason, m.lot_id = o.lot_id, m.unit_cost = o.unit_cost), ', ' order by r.line)
             from public.take_on_rows r join public.stock_movements m on m.id = r.counter_id join public.stock_movements o on o.id = r.former_id
             join public.stock_locations f on f.id = m.from_location_id join public.stock_locations t on t.id = m.to_location_id where r.batch_id = pg_temp.batch('d')),
  '14 warehouse opening opening t t, 2.5 warehouse opening opening t t', 'each opening went out by a counter movement, with its own lot and cost');
select is(pg_temp.goods(), 'Lamp BACK 2 2000', 'none of its goods are left');
select is(pg_temp.undo('d') || ' ' || (select count(*) from public.stock_movements where workspace_id = pg_temp.u(101)), 'undone 0 0 0 2 0 0 used 0 6', 'the call sent once more takes nothing out twice');
select is(concat_ws(', ', pg_temp.call('check', 'd'), pg_temp.call('apply', 'd')), 'ERR DKG11 batch/undone, ERR DKG11 batch/undone', 'a file that was taken back is neither checked nor written');
select is((select b.state || ' ' || coalesce(r.verdict, 'open') || ' ' || (r.record_id is null) from public.take_on_batches b join public.take_on_rows r on r.batch_id = b.id where b.id = pg_temp.batch('2')),
  'applying open true', 'a line of another file that was known by an opening of it is open again');
select is(pg_temp.told(pg_temp.call('check', '2')) || ', ' || pg_temp.told(pg_temp.call('apply', '2')), 'applying 1 0 0 0 1 0, applied 1 0 0 0 0 1', 'and is written now');
select is(pg_temp.used(pg_temp.call('undo', 'c')), '1 I-1 ["stock"]', 'an opening of the other file keeps its item, one that was taken back does not');
select is(pg_temp.undo('2') || ', ' || pg_temp.undo('c') || ' ' || pg_temp.away('items', 'c'), 'undone 0 0 0 1 0 0 used 0, undone 0 0 0 3 0 0 used 0 aaa', 'without stock the items are free, and are switched off');
-- one customer was archived by hand, one supplier is gone; further addresses, contacts and accounts are no use
do $$ begin
  perform pg_temp.point('customer_addresses', 'member_id', pg_temp.record('a', 1));
  perform pg_temp.point('customer_contacts', 'member_id', pg_temp.record('a', 1));
  perform pg_temp.point('supplier_contacts', 'supplier_id', pg_temp.record('b', 1));
  perform pg_temp.point('supplier_bank_revisions', 'supplier_id', pg_temp.record('b', 1));
end $$;
select is(pg_temp.run_as(1, format('select public.billing_customer_archive_v1(%L, %L, true, 1)::text', pg_temp.u(101), pg_temp.record('a', 3))) like '%"archived": true%', true, 'one customer is archived by hand');
insert into kept select 'by hand', archived_at::text || revision from public.billing_parties where member_id = pg_temp.record('a', 3);
select is(pg_temp.undo('a') || ' ' || pg_temp.away('customers', 'a'), 'undone 0 0 0 3 0 0 used 0 aaa', 'the customers go to the archive; further addresses and contacts are no use of one');
select is((select archived_at::text || revision from public.billing_parties where member_id = (select former_id from public.take_on_rows where batch_id = pg_temp.batch('a') and line = 3)),
  (select value from kept where name = 'by hand'), 'one that stood there already is left as it is');
do $$ begin
  delete from public.suppliers where id = pg_temp.record('b', 2);
end $$;
select is(pg_temp.undo('b') || ' ' || pg_temp.away('suppliers', 'b'), 'undone 0 0 0 2 0 0 used 0 a-', 'a supplier that is gone needs nothing, the other one goes to the archive');
select is((select count(*) from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id where b.workspace_id = pg_temp.u(101) and b.state = 'undone' and r.former_id is null), 0::bigint, 'every line keeps which record it had');

-- ── more than 200 lines ──────────────────────────────────────────────────────────────────────────────────
insert into files select 'many', jsonb_agg(jsonb_build_object('key', 'M-' || n, 'company', 'Customer ' || n) order by n) from generate_series(1, 250) n;
select is(pg_temp.bring('customers', '3', pg_temp.rows('many')), 'applied 250 0 0 0 0 250', 'a file of 250 lines is written');
insert into kept values ('late', pg_temp.record('3', 240)::text);
select is(pg_temp.undo('3'), 'undoing 50 0 0 200 0 50 used 0', 'the first call takes 200 back');
select is(concat_ws(', ', pg_temp.call('check', '3'), pg_temp.call('apply', '3')), 'ERR DKG11 batch/undone, ERR DKG11 batch/undone', 'between the calls the file is neither checked nor written');
do $$ begin perform pg_temp.point('standalone_invoice_drafts', 'subject_member_id', (select value::uuid from kept where name = 'late')); end $$;
select is(pg_temp.used(pg_temp.call('undo', '3')) || ' ' || pg_temp.undo('3'), '240 M-240 ["invoice"] applying 50 0 0 200 0 50 used 1',
  'a customer who got an invoice between the calls stops it: the 50 stay, the 200 stay back');
-- one way on: free again, and the rest is taken back
delete from public.standalone_invoice_drafts where workspace_id = pg_temp.u(101);
select is(pg_temp.undo('3'), 'undone 0 0 0 250 0 0 used 0', 'once the customer is free the rest is taken back');
select is((select count(*) from public.billing_parties p join public.take_on_rows r on r.former_id = p.member_id where r.batch_id = pg_temp.batch('3') and p.archived_at is not null), 250::bigint, 'and all of them stand in the archive');
-- the other way on: checked and written again
select is(pg_temp.bring('customers', '3', pg_temp.rows('many')) || ', ' || pg_temp.undo('3'), 'applied 250 0 0 0 0 250, undoing 50 0 0 200 0 50 used 0', 'brought again and taken back again');
do $$ begin perform pg_temp.point('customer_quotes', 'subject_member_id', (select value::uuid from kept where name = 'late')); end $$;
select is(pg_temp.undo('3') || ', ' || pg_temp.told(pg_temp.call('check', '3')) || ', ' || pg_temp.told(pg_temp.call('check', '3')) || ', ' || pg_temp.told(pg_temp.call('apply', '3')),
  'applying 50 0 0 200 0 50 used 1, applying 150 0 0 100 100 50, applying 250 0 0 0 200 50, applied 250 0 0 0 0 250', 'or the file is checked and written once more');
select is((select count(*) || ' ' || count(*) filter (where p.archived_at is null) || ' ' || count(distinct m.member_number) from public.billing_parties p join public.members m on m.id = p.member_id
            where p.workspace_id = pg_temp.u(101) and p.company like 'Customer %'), '250 250 250', 'and there are still 250 customers, all of them standing');
select * from finish();
rollback;
