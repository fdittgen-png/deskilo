-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A file that is taken over marks the lines of people and companies who are here already, by the rules of the forms (1446): what is
-- marked, what one reader alone is told, and that a line says nothing at all of a record its reader does not see.
begin;
select plan(57);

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
create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1446%s', lpad(n::text, 8, '0'))::uuid $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'marks' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, role_permissions, feature_flags)
select pg_temp.u(n), 'Marks ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev', '{"member": ["makeReservations"]}',
       '{"purchases": true, "supplyExpenses": true, "stockManagement": true, "services": true, "customRoles": true, "invoicing": true, "billingCustomers": true, "salesOrders": true, "managedProfiles": true, "sessions": true, "standaloneInvoicing": true, "moneyTab": true, "dataTakeOn": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 looks after its customers; 3 its purchases; 4 belongs to it without a right; 5 owns another one
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(252), pg_temp.u(101), 'customers', array['manageBillingCustomers']), (pg_temp.u(253), pg_temp.u(101), 'buyer', array['managePurchases']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(252), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(253), pg_temp.u(203));

-- one record of each kind, and customers who were joined, erased or are not the same as anybody
insert into public.members (id, workspace_id, status, origin, managed_name) values
  (pg_temp.u(301), pg_temp.u(101), 'customer', 'delegated', ''), (pg_temp.u(302), pg_temp.u(101), 'customer', 'delegated', ''),
  (pg_temp.u(303), pg_temp.u(101), 'active', 'delegated', 'Mia Member'), (pg_temp.u(304), pg_temp.u(101), 'exited', 'delegated', 'Lea Left'),
  (pg_temp.u(305), pg_temp.u(101), 'customer', 'delegated', ''), (pg_temp.u(306), pg_temp.u(101), 'customer', 'delegated', '');
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, vat_id, legal_id, email, phone, postal_code, country_code) values
  (pg_temp.u(301), pg_temp.u(101), 'Paul', 'Boss', 'Dupont S.A.R.L.', 'FR40303265045', '55210055400013', 'office@dupont.test', '01 44 00 00 01', '75001', 'FR'),
  (pg_temp.u(302), pg_temp.u(101), 'Sophie', 'Martin', '', '', '', 'sophie@martin.test', '06 12 34 56 78', '34120', 'FR'),
  (pg_temp.u(305), pg_temp.u(101), 'Jo', 'Ined', '', '', '', 'joined@example.test', '', '', 'FR'),
  (pg_temp.u(306), pg_temp.u(101), 'St.Ives', 'Hall', '', '', '', '', '', '', 'FR');
-- as records_join_v1 leaves it, without the way there
set local session_replication_role = replica;
update public.members set joined_into = pg_temp.u(302) where id = pg_temp.u(305);
set local session_replication_role = origin;
insert into public.managed_identities (member_id, workspace_id, identity) values
  (pg_temp.u(303), pg_temp.u(101), '{"first_name": "Mia", "last_name": "Member", "email": "mia@example.test"}'),
  (pg_temp.u(304), pg_temp.u(101), '{"first_name": "Lea", "last_name": "Left", "email": "left@example.test"}');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(400), pg_temp.u(101), 'Tea Cher');
insert into public.suppliers (id, workspace_id, supplier_number, name, contact, tax_id_entered, tax_identifier, tax_id_kind, country_code)
values (pg_temp.u(401), pg_temp.u(101), 'S1', 'Paper Mill', 'orders@mill.test', 'FR 89 552 100 554', 'FR89552100554', 'vat', 'FR');
insert into public.customer_contacts (id, workspace_id, member_id, name, phone) values (pg_temp.u(451), pg_temp.u(101), pg_temp.u(301), 'Con Tact', '07 00 00 00 01');
insert into public.supplier_contact_roles (id, workspace_id, code, label, sort_order) values (pg_temp.u(460), pg_temp.u(101), 'sales_desk', 'Sales desk', 1);
insert into public.supplier_contacts (id, workspace_id, supplier_id, role_id, name, email)
values (pg_temp.u(452), pg_temp.u(101), pg_temp.u(401), pg_temp.u(460), 'Sel Ler', 'seller@mill.test');

-- A file of one line, brought and checked by a person: its id.
create sequence pg_temp.files;
create function pg_temp.brought(p_user int, p_kind text, p_row jsonb) returns uuid language plpgsql as $f$
declare n int := nextval('pg_temp.files'); v text;
begin
  v := pg_temp.run_as(p_user, format('select public.take_on_stage_v1(%L, %L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(1000 + n), p_kind,
         'file.csv', lpad(to_hex(n), 64, '0'), jsonb_build_array('{"key": "K1", "country_code": "FR"}'::jsonb || p_row)));
  if v like 'ERR%' then raise exception 'not brought: %', v; end if;
  v := v::jsonb ->> 'batch_id';
  perform set_config('marks.answer', pg_temp.run_as(p_user, format('select (public.take_on_check_v1(%L, %L) - ''batch_id'')::text', pg_temp.u(101), v)), true);
  return v::uuid;
end $f$;
-- Everything a person is answered about a file but the values they brought: the check, the lines, each filter, the count and the table.
create function pg_temp.told(p_user int, p_file uuid) returns text language plpgsql as $f$
declare v text := ''; f text;
begin
  foreach f in array array['all', 'remarked', 'accepted', 'refused', 'known'] loop
    v := v || f || pg_temp.run_as(p_user, format($q$select jsonb_set(x, '{lines}', (select coalesce(jsonb_agg(l - 'data'), '[]') from jsonb_array_elements(x -> 'lines') l))::text
                                                   from public.take_on_lines_v1(%L, %L, %L) x$q$, pg_temp.u(101), p_file, f));
  end loop;
  return v || ' count ' || pg_temp.run_as(p_user, format('select public.take_on_remarked_v1(%L, %L)::text', pg_temp.u(101), p_file))
    || ' table ' || pg_temp.run_as(p_user, format($q$select string_agg((to_jsonb(r) - array['id', 'batch_id', 'data', 'created_datetime', 'modified_datetime'])::text, '')
                                                     from public.take_on_rows r where batch_id = %L$q$, p_file))
    || ' files ' || pg_temp.run_as(p_user, format('select counts::text from public.take_on_batches where id = %L', p_file));
end $f$;
-- The remarks of the first line as a person reads them, in short: alike, kind, strength, relation, name.
create function pg_temp.marks(p_user int, p_file uuid) returns text language sql as $f$
  select pg_temp.run_as(p_user, format($q$select string_agg(concat_ws(' ', m ->> 'alike', m ->> 'kind', m ->> 'strength', m ->> 'relation', m ->> 'name', m #>> '{of,name}'), ', ' order by o)
    from public.take_on_lines_v1(%L, %L) x, jsonb_array_elements(x #> '{lines,0,remarks}') with ordinality y(m, o)$q$, pg_temp.u(101), p_file)) $f$;
create function pg_temp.stored(p_file uuid) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', m ->> 'alike', m ->> 'kind', (m ->> 'record_id')::uuid = any (array[pg_temp.u(301), pg_temp.u(302), pg_temp.u(306), pg_temp.u(401)])), ', ')
    from public.take_on_rows r, jsonb_array_elements(r.remarks) m where r.batch_id = p_file $f$;

create temp table brought (what text primary key, file uuid);
-- ── the first question ──
insert into brought select 'vat', pg_temp.brought(2, 'customers', '{"company": "Another Name", "vat_id": "fr 40 303 265 045"}');
insert into brought select 'vat unseen', pg_temp.brought(3, 'suppliers', '{"name": "Another Name", "vat_id": "fr 40 303 265 045"}');
select is(pg_temp.stored((select file from brought where what = 'vat')), 'vat_id customer t', 'a row with the VAT number of a customer, written with blanks, is marked');
select is(pg_temp.stored((select file from brought where what = 'vat unseen')), null, 'and one whose record the reader does not see is not');

-- ── each reason, as the forms say it ──
select is(pg_temp.marks(2, pg_temp.brought(2, 'customers', f::jsonb)), said, why) from (values
  ('{"company": "New", "legal_id": "552 100 554 00013"}', 'legal_id customer probably same Dupont S.A.R.L.', 'the registration number'),
  ('{"first_name": "S", "last_name": "M", "email": " SOPHIE@martin.test "}', 'email customer probably same Sophie Martin', 'the e-mail address in other letters'),
  ('{"first_name": "S", "last_name": "M", "phone": "+33 6 12 34 56 78"}', 'phone customer could_be same Sophie Martin', 'the telephone number in its international form'),
  ('{"first_name": "Sophie", "last_name": "Martin", "postal_code": "34 120"}', 'name customer could_be same Sophie Martin', 'the name with the postal code'),
  ('{"first_name": "Sophie", "last_name": "Martin"}', 'name customer name_only same Sophie Martin', 'the name alone'),
  ('{"first_name": "Eve", "last_name": "New", "email": "office@dupont.test"}', 'email customer probably works_for Dupont S.A.R.L.', 'a person with the address of a company works for it'),
  ('{"first_name": "J", "last_name": "I", "email": "joined@example.test"}', null, 'a record that was joined is no remark'),
  ('{"first_name": "Nobody", "last_name": "Here"}', null, 'and nobody is none')) x(f, said, why);

-- ── what a file said before is said still ──
select is(pg_temp.marks(2, pg_temp.brought(2, 'customers', f::jsonb)), said, why) from (values
  ('{"first_name": "St Ives", "last_name": "Hall"}', 'name customer name_only same St.Ives Hall', 'a name that differs by a sign only'),
  ('{"company": "Paul Boss"}', 'name customer name_only same Dupont S.A.R.L.', 'a company called like the person of a customer'),
  ('{"company": "Other", "first_name": "Paul", "last_name": "Boss"}', 'name customer name_only same Dupont S.A.R.L.', 'the same person at two companies')) x(f, said, why);
select is(pg_temp.marks(3, pg_temp.brought(3, 'suppliers', '{"name": "New", "contact": "Orders@Mill.test"}')), 'email supplier probably same Paper Mill', 'the address in the contact of a supplier');
select is(pg_temp.marks(3, pg_temp.brought(3, 'suppliers', '{"name": "New", "vat_id": "FR89 552100554"}')), 'vat_id supplier probably same Paper Mill', 'and the VAT number of one');

-- ── each kind of record: told to who reads it, and to nobody else ──
create temp table kinds (what text, file_kind text, blind int, facts jsonb, said text);
insert into kinds values
  ('member', 'customers', 2, '{"first_name": "M", "last_name": "X", "email": "mia@example.test"}', 'email member probably same Mia Member'),
  ('somebody who left', 'customers', 2, '{"first_name": "L", "last_name": "X", "email": "left@example.test"}', 'email former_member probably same Lea Left'),
  ('teacher', 'customers', 2, '{"first_name": "Tea", "last_name": "Cher"}', 'name teacher name_only same Tea Cher'),
  ('supplier', 'customers', 2, '{"company": "Other", "vat_id": "FR89552100554"}', 'vat_id supplier probably same Paper Mill'),
  ('contact of a supplier', 'customers', 2, '{"first_name": "S", "last_name": "X", "email": "seller@mill.test"}', 'email supplier_contact probably same Sel Ler Paper Mill'),
  ('customer', 'suppliers', 3, '{"name": "Other", "contact": "sophie@martin.test"}', 'email customer probably same Sophie Martin'),
  ('contact of a customer', 'suppliers', 3, '{"name": "Other", "contact": "+33 7 00 00 00 01"}', 'phone customer_contact could_be same Con Tact Dupont S.A.R.L.');
create temp table asked as
select k.*, pg_temp.brought(1, file_kind, facts) as seen, pg_temp.brought(blind, file_kind, facts) as unseen, current_setting('marks.answer') as answer from kinds k;
create temp table nobody as
select k as file_kind, u as blind, pg_temp.brought(u, k, case k when 'customers' then '{"first_name": "Nobody", "last_name": "Here"}' else '{"name": "Nobody Here"}' end::jsonb) as file,
       current_setting('marks.answer') as answer,
       pg_temp.brought(1, k, case k when 'customers' then '{"first_name": "Nobody", "last_name": "Here"}' else '{"name": "Nobody Here"}' end::jsonb) as of_owner from (values ('customers', 2), ('suppliers', 3)) x(k, u);
select is(pg_temp.marks(1, seen), said, 'who reads it is told: ' || what) from asked;
select is(a.answer || pg_temp.told(a.blind, a.unseen), n.answer || pg_temp.told(n.blind, n.file), 'who does not is answered as for nobody: ' || a.what)
  from asked a join nobody n using (file_kind, blind);
select is(pg_temp.told(a.blind, a.seen), pg_temp.told(n.blind, n.of_owner), 'also in a file somebody else had checked: ' || a.what)
  from asked a join nobody n using (file_kind, blind);
select is(pg_temp.run_as(1, format('select public.take_on_remarked_v1(%L, %L)::text', pg_temp.u(101), seen)), '1', 'the line counts for its reader') from asked where what = 'teacher';

-- ── the ways in ──
select is(pg_temp.run_as(1, 'select count(*)::text from public.take_on_row_remarks'), 'ERR 42501', 'no client reads what one reader is told');
select is(pg_temp.run_as(4, format('select public.take_on_lines_v1(%L, %L)::text', pg_temp.u(101), (select file from brought where what = 'vat'))),
  'ERR DKN01', 'who may bring no file at all is told so before a file is said to be unknown');
select is(pg_temp.run_as(3, format('select public.take_on_lines_v1(%L, %L)::text', pg_temp.u(101), (select file from brought where what = 'vat'))),
  'ERR DKG11 batch/unknown', 'who brings files of another kind does not know this one');
select is(pg_temp.run_as(2, format('select public.take_on_lines_v1(%L, %L, ''odd'')::text', pg_temp.u(101), (select file from brought where what = 'vat'))),
  'ERR DKG11 filter/unknown', 'an unknown choice of lines is refused');
select is((select count(*) from unnest(array['authenticated', 'anon']) w where has_function_privilege(w, 'public.same_person_hits(uuid,jsonb,text,uuid,jsonb,uuid[])', 'execute')),
  0::bigint, 'the comparison without its guard is the server''s alone');

-- ── nothing outlives its line ──
update public.session_practitioners set display_name = 'Tea Renamed' where id = pg_temp.u(400);
select is(pg_temp.marks(1, (select seen from asked where what = 'teacher')), 'name teacher name_only same Tea Renamed', 'a remark names its record as it is called now');
update public.take_on_rows set data = null, remarks = null where batch_id = (select seen from asked where what = 'teacher');
select is((select count(*) from public.take_on_row_remarks x join public.take_on_rows r on r.id = x.row_id where r.batch_id = (select seen from asked where what = 'teacher')),
  0::bigint, 'emptying a line takes along what its reader was told');

-- ── the records that were joined into one's own ──
insert into public.members (id, workspace_id, status, origin) select pg_temp.u(n), pg_temp.u(101), 'customer', 'delegated' from generate_series(310, 313) n;
-- 310 and 311 end at person 4, one behind the other, and 312 at person 2; 313 is nobody's but another customer's
set local session_replication_role = replica;
update public.members m set joined_into = pg_temp.u(x.into_) from (values (311, 204), (310, 311), (312, 202), (313, 302)) x(id, into_) where m.id = pg_temp.u(x.id);
set local session_replication_role = origin;
create function pg_temp.joined(p_user int, p_space int default 101) returns text language sql as $f$
  select replace(pg_temp.run_as(p_user, format($q$select concat(jsonb_typeof(x), ' ', (select string_agg(right(e ->> 'record_id', 3) || ' into ' || right(e ->> 'joined_into', 3), ', ' order by e ->> 'record_id')
    from jsonb_array_elements(x) e)) from public.my_joined_records_v1(%L) x$q$, pg_temp.u(p_space))), 'array ', '') $f$;
select is(pg_temp.joined(2), '312 into 202', 'a person is told which record was joined into their own');
select is(pg_temp.joined(4), '310 into 311, 311 into 204', 'and of a chain each step, but nothing of the records of others');
select is(pg_temp.joined(1), '', 'whoever runs the business has none of their own: the list is empty');
select is(pg_temp.joined(5), '', 'and so it is for somebody who does not belong to it');
select is(pg_temp.joined(4, 102), '', 'or asks another business');
set local session_replication_role = replica;
update public.members set joined_into = null where id = pg_temp.u(311);
set local session_replication_role = origin;
select is(pg_temp.joined(4), '', 'once the records are separated again it says nothing any more');
select ok(not has_function_privilege('anon', 'public.my_joined_records_v1(uuid)', 'execute'), 'nobody asks without an account');

-- ── where a letter about an invoice of before goes ──
-- the invoice is older than the joining: nothing new is written for a joined record
set local session_replication_role = replica;
update public.members set joined_into = null where id = pg_temp.u(305);
set local session_replication_role = origin;
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, issued_at)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(n - 600), pg_temp.u(201), 'MA-' || n, 'T', '[]'::jsonb, 12000, 'EUR', 'A', 'Marks', 'Owner', 'sig', now()
  from unnest(array[902, 905]) n;
set local session_replication_role = replica;
update public.members set joined_into = pg_temp.u(302) where id = pg_temp.u(305);
update public.billing_parties set email = 'new@martin.test' where member_id = pg_temp.u(302);
create function pg_temp.letter_to(p_invoice int) returns text language sql as $f$ select public.invoice_customer_address(pg_temp.u(p_invoice))::text $f$;
select is(pg_temp.letter_to(905), '{"address": "new@martin.test", "problem": null}', 'a letter about an invoice of a joined record goes to the address of the record that stays');
select is(pg_temp.letter_to(902), '{"address": "new@martin.test", "problem": null}', 'as one about its own invoices does');
update public.billing_parties set email = '' where member_id = pg_temp.u(302);
select is(pg_temp.letter_to(905), '{"address": "joined@example.test", "problem": null}', 'where that one has none, to the address of the record the invoice was written for');
update public.billing_parties set email = '' where member_id = pg_temp.u(305);
select is(pg_temp.letter_to(905), '{"address": null, "problem": null}', 'and nowhere when neither has one');
set local session_replication_role = origin;

-- ── right after a file was loaded ──
-- What is known of the tables is from before the load, but for their size: the comparison must ask the index of the compared keys, not
-- read every record of the business.
analyze public.members;
analyze public.billing_parties;
insert into public.members (id, workspace_id, status, origin) select pg_temp.u(10000 + n), pg_temp.u(102), 'customer', 'delegated' from generate_series(1, 3000) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, email, country_code)
select pg_temp.u(10000 + n), pg_temp.u(102), 'Load' || md5(n::text), 'Ed' || n, 'loaded' || n || '@example.test', 'FR' from generate_series(1, 3000) n;
-- The indexes made anew count the records and tell nothing else of them: so the planner starts from the same knowledge wherever this
-- runs. A table looked at while it was empty would tell it that every way costs nothing.
reindex table public.members;
reindex table public.billing_parties;
-- Measured is what the comparison asks: the records of customers and members it reads, and the two indexes of the compared keys.
create function pg_temp.asked_of(p_index text) returns bigint language sql as $f$ select coalesce(pg_stat_get_xact_numscans(p_index::regclass), 0) $f$;
create function pg_temp.records_read() returns text language plpgsql as $f$
declare v_before bigint; v_customers bigint := pg_temp.asked_of('public.billing_parties_compared_idx'); v_names bigint := pg_temp.asked_of('public.members_shown_name_idx'); v_read bigint; begin
  select sum(coalesce(seq_tup_read, 0) + coalesce(idx_tup_fetch, 0)) into v_before from pg_stat_xact_user_tables where relname in ('billing_parties', 'members');
  perform set_config('marks.answer', public.same_person_hits(pg_temp.u(102), '{"first_name": "L", "last_name": "E", "email": "loaded77@example.test"}', null, null,
    '{"people": true, "detail": true, "customers": true, "contacts": true, "personal": true, "members": true, "services": true, "suppliers": true, "supplier_contacts": true}') #>> '{hits,0,name}', true);
  select sum(coalesce(seq_tup_read, 0) + coalesce(idx_tup_fetch, 0)) - v_before into v_read from pg_stat_xact_user_tables where relname in ('billing_parties', 'members');
  return concat(case when v_read < 100 then 'a handful' else v_read::text end, ', customers by key ', pg_temp.asked_of('public.billing_parties_compared_idx') > v_customers,
    ', names by key ', pg_temp.asked_of('public.members_shown_name_idx') > v_names);
end $f$;
select is(pg_temp.records_read(), 'a handful, customers by key t, names by key t', 'one question to 3,000 records loaded since asks the indexes and reads a handful of them');
select is(current_setting('marks.answer'), 'Load' || md5('77') || ' Ed77', 'and finds the one it asks for');

select * from finish();
rollback;
