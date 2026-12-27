-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who is here already with the facts of a form (1434): each reason with its strength, each kind of record with a reader who
-- may and one who may not read it, and two records told apart.
begin;
select plan(77);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001434' || lpad(n::text, 4, '0'))::uuid;
$$;
-- 6 who sees the directory and checks people in; 1 the owner, 2 who manages the customers only, 3 who manages the members only, 4 a member, 5 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'same-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
select pg_temp.u(w), 'Same ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o), '{"member": ["makeReservations"]}',
       '{"billingCustomers": true, "managedProfiles": true, "sessions": true, "supplyExpenses": true, "salesOrders": true, "customRoles": true, "invoicing": true, "standaloneInvoicing": true, "moneyTab": true}'
  from (values (101, 1), (102, 5)) x(w, o);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active'), (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active');
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'customers', array['manageBillingCustomers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'people', array['manageMembers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
  insert into public.workspace_roles (workspace_id, key, permissions) values (pg_temp.u(101), 'desk', array['viewDirectory', 'checkInSessions']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(206));
end $$;
-- the customers: a person, one with a number nobody can read, a company, two who share an address, an archived one, one met once
insert into public.members (id, workspace_id, status, one_time)
select pg_temp.u(n), pg_temp.u(101), 'customer', n = 308 from unnest(array[301, 302, 303, 304, 305, 307, 308]) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, vat_id, legal_id, email, phone, postal_code, country_code, archived_at) values
  (pg_temp.u(301), pg_temp.u(101), 'Sophie', 'Martin', '', '', '', 'sophie.martin@example.test', '06 12 34 56 78', '34120', 'FR', null),
  (pg_temp.u(302), pg_temp.u(101), 'Unread', 'Number', '', '', '', '', '99887766', '', 'BI', null),
  (pg_temp.u(303), pg_temp.u(101), 'Paul', 'Boss', 'Dupont S.A.R.L.', 'FR89552100554', '55210055400013', 'office@dupont.test', '', '75001', 'FR', null),
  (pg_temp.u(304), pg_temp.u(101), 'Ada', 'Shared', '', '', '', 'family@example.test', '', '', 'FR', null),
  (pg_temp.u(305), pg_temp.u(101), 'Ben', 'Shared', '', '', '', 'family@example.test', '', '', 'FR', null),
  (pg_temp.u(307), pg_temp.u(101), 'Arc', 'Hived', '', '', '', 'archived@example.test', '', '', 'FR', now()),
  (pg_temp.u(308), pg_temp.u(101), 'On', 'Ce', '', '', '', 'once@example.test', '', '', 'FR', null);
insert into public.members (id, workspace_id, status) select pg_temp.u(320 + n), pg_temp.u(101), 'customer' from generate_series(1, 11) n;
insert into public.billing_parties (member_id, workspace_id, first_name, last_name, country_code)
select pg_temp.u(320 + n), pg_temp.u(101), 'Many', 'Same', 'FR' from generate_series(1, 11) n;
-- without an account: a member, somebody who left, somebody erased, a client at the desk, and one of the other business
insert into public.members (id, workspace_id, status, origin, managed_name) values
  (pg_temp.u(309), pg_temp.u(101), 'active', 'delegated', 'Mia MEMBER'), (pg_temp.u(310), pg_temp.u(101), 'exited', 'delegated', 'Lea LEFT'),
  (pg_temp.u(306), pg_temp.u(101), 'active', 'delegated', 'Pair ED'), (pg_temp.u(311), pg_temp.u(101), 'exited', 'delegated', 'Era SED'),
  (pg_temp.u(312), pg_temp.u(101), 'active', 'guest', 'Desk CLIENT'), (pg_temp.u(313), pg_temp.u(102), 'active', 'delegated', 'Els EWHERE');
insert into public.managed_identities (member_id, workspace_id, identity) values
  (pg_temp.u(309), pg_temp.u(101), '{"first_name": "Mia", "last_name": "Member", "email": "mia@example.test"}'),
  (pg_temp.u(310), pg_temp.u(101), '{"first_name": "Lea", "last_name": "Left", "email": "left@example.test"}'),
  (pg_temp.u(311), pg_temp.u(101), '{"first_name": "Era", "last_name": "Sed", "email": "erased@example.test"}'),
  (pg_temp.u(312), pg_temp.u(101), '{"first_name": "Desk", "last_name": "Client"}'),
  (pg_temp.u(313), pg_temp.u(102), '{"first_name": "Els", "last_name": "Ewhere", "email": "elsewhere@example.test"}');
insert into public.client_record_disposals (workspace_id, member_id, action, cause, request_id, disposed_by_member_id)
values (pg_temp.u(101), pg_temp.u(311), 'erase', 'membership_erasure', pg_temp.u(991), pg_temp.u(201));
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(400), pg_temp.u(101), 'Tea Cher');
insert into public.suppliers (id, workspace_id, supplier_number, name, tax_id_entered, tax_identifier, tax_id_kind, country_code)
values (pg_temp.u(401), pg_temp.u(101), 'S1', 'Paper Mill', 'FR 40 303 265 045', 'FR40303265045', 'vat', 'FR');
insert into public.customer_contacts (id, workspace_id, member_id, name, phone) values (pg_temp.u(451), pg_temp.u(101), pg_temp.u(303), 'Con Tact', '07 00 00 00 01');
insert into public.supplier_contact_roles (id, workspace_id, code, label, sort_order) values (pg_temp.u(460), pg_temp.u(101), 'sales_desk', 'Sales desk', 1);
insert into public.supplier_contacts (id, workspace_id, supplier_id, role_id, name, email)
values (pg_temp.u(452), pg_temp.u(101), pg_temp.u(401), pg_temp.u(460), 'Sel Ler', 'Seller@mill.test');

-- The answer to somebody's question, or the code of the refusal.
create function pg_temp.raw(n int, p_facts text, p_kind text default null, p_id uuid default null) returns jsonb language plpgsql as $$
-- the ids are made before the role changes: it may not run the helpers of this file
declare v jsonb; v_ws uuid := pg_temp.u(101); begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  set local role authenticated;
  begin v := public.same_person_v1(v_ws, p_facts::jsonb, p_kind, p_id);
  exception when others then v := jsonb_build_object('error', sqlstate, 'said', sqlerrm); end;
  reset role;
  return v;
end $$;
-- The same in one line: kind, name, strength, reason and relation of each hit.
create function pg_temp.ask(n int, p_facts text, p_kind text default null, p_id uuid default null) returns text language sql as $$
  select case when r ? 'error' and r ->> 'error' not like 'DK%' then r ->> 'said' when r ? 'error' then r ->> 'error' else
    coalesce((select string_agg(concat_ws(' ', h ->> 'kind', h ->> 'name', h ->> 'strength', h ->> 'reason', h ->> 'relation'), '; ' order by o)
                from jsonb_array_elements(r -> 'hits') with ordinality x(h, o)), '') end from pg_temp.raw(n, p_facts, p_kind, p_id) r
$$;
-- Somebody says that a record is none of the others.
create function pg_temp.apart(n int, p_kind text, p_id int, p_others jsonb, p_request int) returns jsonb language plpgsql as $$
declare v jsonb; v_ws uuid := pg_temp.u(101); v_one uuid := pg_temp.u(p_id); v_request uuid := pg_temp.u(p_request); begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true);
  set local role authenticated;
  begin v := public.people_tell_apart_v1(v_ws, p_kind, v_one, p_others, v_request);
  exception when others then v := jsonb_build_object('error', sqlstate, 'said', sqlerrm); end;
  reset role;
  return v;
end $$;

select is(pg_temp.ask(1, '{"first_name":"Zoe","last_name":"Other","email":" Sophie.Martin@Example.TEST "}'), 'customer Sophie Martin probably email same', 'the same e-mail address in other letters is found');
select is(pg_temp.ask(3, '{"first_name":"Zoe","last_name":"Other","email":"sophie.martin@example.test"}'), '', 'and a reader without the right learns nothing');
select is(pg_temp.raw(3, '{"email":"sophie.martin@example.test"}'), pg_temp.raw(3, '{"email":"nobody@example.test"}'), 'the answer is letter for letter the one for nobody');
select is(pg_temp.ask(4, '{"email":"sophie.martin@example.test"}'), 'DKN01', 'whoever may make none of the records is refused');
select is(pg_temp.ask(5, '{"email":"sophie.martin@example.test"}'), 'DKN01', 'and so is the owner of another business');
select is(pg_temp.ask(1, '{}'), '', 'no facts, no answer');
select is(pg_temp.ask(1, '{"first_name":" ","email":"","phone":null,"company":" "}'), '', 'nor for blank ones');
select is(pg_temp.ask(1, '[]'), '', 'nor for a list');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"06 12 34 56 78","country_code":"FR"}'), 'customer Sophie Martin could_be phone same', 'telephone: a French number');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"+33 6 12 34 56 78","country_code":"FR"}'), 'customer Sophie Martin could_be phone same', 'telephone: its international form');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"0033 (0)6.12.34.56.78","country_code":""}'), 'customer Sophie Martin could_be phone same', 'telephone: with two zeros and dots');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"06 12 34 56 78","country_code":""}'), 'customer Sophie Martin could_be phone same', 'telephone: read with the country of the business');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"06 12 34 56 78","country_code":"DE"}'), '', 'telephone: the same digits in another country are another number');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"1234"}'), '', 'a very short number is not compared');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"9988 7766","country_code":"BI"}'), 'customer Unread Number could_be phone same', 'a number that cannot be read is compared by its digits');
select is(pg_temp.ask(1, '{"first_name":"MARTIN,","last_name":"Sophie","postal_code":"34 120"}'), 'customer Sophie Martin could_be name_postal_code same', 'name and postal code');
select is(pg_temp.ask(1, '{"first_name":"sophie","last_name":"martin"}'), 'customer Sophie Martin name_only name same', 'the name alone');
select is(pg_temp.ask(1, '{"first_name":"sophie","last_name":"martin","phone":"0612345678","email":"sophie.martin@example.test"}'), 'customer Sophie Martin probably email same', 'two reasons give one hit with the stronger');
select is(pg_temp.raw(1, '{"first_name":"sophie","last_name":"martin","phone":"0612345678","email":"sophie.martin@example.test"}') -> 'hits' -> 0 -> 'reasons', '["email", "phone", "name"]'::jsonb, 'and names each');
select is(pg_temp.ask(1, '{"company":"Zz","vat_id":"fr 89.552-100 554"}'), 'customer Dupont S.A.R.L. probably vat_id same', 'VAT number with blanks, dots and small letters');
select is(pg_temp.ask(1, '{"company":"Zz","vat_id":"89552100554","country_code":"FR"}'), 'customer Dupont S.A.R.L. probably vat_id same', 'VAT number without its country');
select is(pg_temp.ask(1, '{"company":"Zz","legal_id":"552 100 554 00013"}'), 'customer Dupont S.A.R.L. probably legal_id same', 'registration number');
select is(pg_temp.ask(1, '{"company":"DUPONT SARL"}'), 'customer Dupont S.A.R.L. name_only name same', 'a company by its name');
select is(pg_temp.ask(1, '{"first_name":"Zz","email":"office@dupont.test"}'), 'customer Dupont S.A.R.L. probably email works_for', 'a person against a company works for it');
select is(pg_temp.ask(1, '{"company":"Zz","email":"sophie.martin@example.test"}'), 'customer Sophie Martin probably email contact_of', 'a company against a person: a contact of it');
select is(pg_temp.ask(1, '{"last_name":"Zz","email":"family@example.test"}'), 'customer Ada Shared probably email same; customer Ben Shared probably email same', 'an address two people share gives both');
select is(pg_temp.ask(1, '{"last_name":"Zz","email":"left@example.test"}'), 'former_member Lea LEFT probably email same', 'somebody who left is found');
select is(pg_temp.ask(1, '{"first_name":"Era","last_name":"Sed","email":"erased@example.test"}'), '', 'somebody erased never is');
select is(pg_temp.ask(1, '{"last_name":"Zz","email":"archived@example.test"}'), 'customer Arc Hived probably email same', 'an archived customer is found');
select is(pg_temp.raw(1, '{"email":"archived@example.test"}') -> 'hits' -> 0 ->> 'archived', 'true', 'and named so');
select is(pg_temp.raw(1, '{"email":"once@example.test"}') -> 'hits' -> 0 ->> 'one_time', 'true', 'a customer met once is named so');
select is((pg_temp.raw(1, '{"email":"sophie.martin@example.test"}') -> 'hits' -> 0) - 'id' - 'since' - 'reasons' - 'roles', '{"kind": "customer", "name": "Sophie Martin", "relation": "same", "strength": "probably", "reason": "email", "until": null, "archived": false, "one_time": false, "invoices": 0}'::jsonb, 'what the sentence of the form needs');
select is(pg_temp.ask(1, '{"last_name":"Zz","email":"mia@example.test"}'), 'member Mia MEMBER probably email same', 'a member');
select is(pg_temp.ask(2, '{"last_name":"Zz","email":"mia@example.test"}'), '', 'whoever does not read the details of members does not learn it by the address');
select is(pg_temp.ask(1, '{"first_name":"Desk","last_name":"Client"}'), 'client Desk CLIENT name_only name same', 'a client at the desk');
select is(pg_temp.ask(2, '{"first_name":"Desk","last_name":"Client"}'), '', 'not for whoever only manages the customers');
select is(pg_temp.ask(1, '{"name":"Tea Cher"}'), 'teacher Tea Cher name_only name same', 'a teacher');
select is(pg_temp.ask(2, '{"name":"Tea Cher"}'), '', 'not for whoever reads no teachers');
select is(pg_temp.ask(1, '{"company":"Zz","vat_id":"FR40303265045"}'), 'supplier Paper Mill probably vat_id same', 'a supplier');
select is(pg_temp.ask(2, '{"company":"Zz","vat_id":"FR40303265045"}'), '', 'not for whoever reads no suppliers');
select is(pg_temp.ask(1, '{"last_name":"Zz","phone":"+33 7 00 00 00 01"}'), 'customer_contact Con Tact could_be phone same', 'the contact of a customer, read with the country of the customer');
select is(pg_temp.raw(1, '{"phone":"+33700000001"}') #>> '{hits,0,of,name}', 'Dupont S.A.R.L.', 'and of which company');
select is(pg_temp.ask(3, '{"phone":"+33700000001"}'), '', 'not for whoever reads no customers');
select is(pg_temp.ask(1, '{"last_name":"Zz","email":"seller@mill.test"}'), 'supplier_contact Sel Ler probably email same', 'the contact of a supplier');
select is(pg_temp.ask(2, '{"email":"seller@mill.test"}'), '', 'not for whoever reads no suppliers');
select is(pg_temp.ask(1, '{"email":"elsewhere@example.test"}'), '', 'nothing is said about another business');
select is(jsonb_array_length(pg_temp.raw(1, '{"first_name":"Many","last_name":"Same"}') -> 'hits') || ' ' || (pg_temp.raw(1, '{"first_name":"Many","last_name":"Same"}') ->> 'more'), '10 true', 'ten are answered, and that there are more');
select is(pg_temp.ask(1, '{"email":"family@example.test"}', 'customer', pg_temp.u(304)), 'customer Ben Shared probably email same', 'an open record is not its own hit');
select is(pg_temp.apart(2, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(305))), 901) ->> 'told_apart', '1', 'it is somebody else');
select is(pg_temp.apart(2, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(305))), 901) ->> 'replayed', 'true', 'the same request twice is answered from the first');
select is(pg_temp.apart(2, 'customer', 305, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(304))), 902) ->> 'told_apart', '1', 'said from the other side');
select is((select count(*)::int from public.people_told_apart), 1, 'one pair stands');
select is(pg_temp.ask(1, '{"email":"family@example.test"}', 'customer', pg_temp.u(304)) || pg_temp.ask(1, '{"email":"family@example.test"}', 'customer', pg_temp.u(305)), '', 'and the question does not come again, from neither');
select is(pg_temp.apart(2, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'supplier', 'id', pg_temp.u(401))), 903) ->> 'error', 'DKQ06', 'a record they do not read');
select is(pg_temp.apart(2, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(999))), 904) ->> 'error', 'DKQ06', 'is refused like one that does not exist');
select is(pg_temp.apart(2, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(304))), 905) ->> 'error', 'DKQ06', 'nobody is told apart from themselves');
select is(pg_temp.apart(4, 'customer', 304, jsonb_build_array(jsonb_build_object('kind', 'customer', 'id', pg_temp.u(305))), 906) ->> 'error', 'DKN01', 'nor by whoever may make none of the records');
insert into public.people_told_apart (workspace_id, one_kind, one_id, other_kind, other_id) values
  (pg_temp.u(101), 'member', pg_temp.u(306), 'supplier', pg_temp.u(401)), (pg_temp.u(101), 'member', pg_temp.u(305), 'customer_contact', pg_temp.u(451));
insert into public.client_record_disposals (workspace_id, member_id, action, cause, request_id, disposed_by_member_id) values (pg_temp.u(101), pg_temp.u(306), 'erase', 'membership_erasure', pg_temp.u(990), pg_temp.u(201));
delete from public.customer_contacts where id = pg_temp.u(451);
select is((select count(*)::int from public.people_told_apart), 1, 'a pair is lifted with the erasure or the end of either record');
-- the link has a command of its own, which asks the member first: here only the linked row is wanted
alter table public.session_practitioners disable trigger session_practitioners_consent;
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values (pg_temp.u(410), pg_temp.u(101), 'Mia Member', pg_temp.u(309));
alter table public.session_practitioners enable trigger session_practitioners_consent;
select is(pg_temp.ask(1, '{"first_name": "Mia", "last_name": "Member"}'), 'member Mia MEMBER name_only name same', 'a teacher who is a member is one hit');
select is(pg_temp.raw(1, '{"first_name": "Mia", "last_name": "Member"}') #> '{hits,0,roles}', '["teacher"]'::jsonb, 'with what they are besides');
select is(pg_temp.raw(1, '{"email": "SAME-4@example.test"}') #>> '{hits,0,id}', pg_temp.u(204)::text, 'a member is found by the address of their account');
select is(pg_temp.ask(3, '{"email": "same-4@example.test"}'), '', 'not for whoever does not read the addresses of members');
select lives_ok($$ select set_config('request.jwt.claim.sub', pg_temp.u(4)::text, true), set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(4), 'role', 'authenticated')::text, true) $$, 'member 4 is signed in');
set local role authenticated;
select lives_ok($$ update public.profiles set phone = '06 11 22 33 44', country_code = 'FR' where id = auth.uid() $$, 'whoever saves their own profile still does');
reset role;
select is(pg_temp.raw(1, '{"phone": "+33611223344"}') #>> '{hits,0,id}', pg_temp.u(204)::text, 'and is found by what they saved');
select is(array[public.phone_compared('06 1234 5678', 'IT'), public.phone_compared('06 20 123 4567', 'HU'), public.phone_compared('8 912 345 67 89', 'RU'), public.phone_compared('(212) 555-0100', 'US'), public.phone_compared('1 212 555 0100', 'CA'), public.phone_compared('33612345678', 'FR')],
  array['+390612345678', '+36201234567', '+79123456789', '+12125550100', '+12125550100', '+33612345678'], 'each country leaves out what its national form begins with');
-- 6 sees the directory and checks people in, no more; member 4 is shown under another name than the one of their papers
update public.profiles set display_name = 'Nicky Shown', first_name = 'Legal', last_name = 'Paper', company = 'Nicky Holding' where id = pg_temp.u(4);
select is(pg_temp.raw(6, '{"first_name":"Legal","last_name":"Paper"}'), pg_temp.raw(6, '{"first_name":"No","last_name":"Body"}'), 'by the directory alone, another name than the one shown is answered like the name of nobody');
select is(pg_temp.raw(6, '{"company":"Nicky Holding"}'), pg_temp.raw(6, '{"company":"No Body"}'), 'and so is the company of a member');
select is(pg_temp.ask(6, '{"first_name":"Nicky","last_name":"Shown"}'), 'member Nicky Shown name_only name same', 'the name shown is a quiet hit');
select is(pg_temp.ask(1, '{"first_name":"Legal","last_name":"Paper"}'), 'member Nicky Shown name_only name same', 'with the full right: the other name');
select is(pg_temp.ask(1, '{"company":"Nicky Holding"}'), 'member Nicky Shown name_only name contact_of', 'the company');
select is(pg_temp.ask(1, '{"first_name":"Nicky","last_name":"Shown"}'), 'member Nicky Shown name_only name same', 'and the name shown');
select is(pg_temp.raw(6, '{"first_name":"Nicky","last_name":"Shown","company":"Nicky Holding","email":"same-4@example.test","party":"person"}') #> '{hits,0,reasons}', '["name"]'::jsonb, 'a hit names only the reasons the caller reads');
select is(pg_temp.raw(6, '{"first_name":"Many","last_name":"Same"}'), pg_temp.raw(6, '{"first_name":"No","last_name":"Body"}'), 'records the caller does not read are not counted either');
insert into public.people_told_apart (workspace_id, one_kind, one_id, other_kind, other_id) values (pg_temp.u(101), 'member', pg_temp.u(204), 'supplier', pg_temp.u(401));
select is(pg_temp.raw(6, '{"first_name":"Nicky","last_name":"Shown"}', 'supplier', pg_temp.u(401)), pg_temp.raw(6, '{"first_name":"Nicky","last_name":"Shown"}'), 'an open record the caller does not read changes nothing');
select is(pg_temp.ask(1, '{"first_name":"Nicky","last_name":"Shown"}', 'supplier', pg_temp.u(401)), '', 'one they read leaves out who it was told apart from');
update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": false}' where id = pg_temp.u(101);
select is(pg_temp.ask(2, '{"email":"sophie.martin@example.test"}'), 'DKG01', 'a right whose function is switched off');

select * from finish();
rollback;
