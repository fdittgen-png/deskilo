-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Two people who change the same supplier, its terms or one of its contacts do not undo each other: a save names what its form
-- showed; a value that is another one by now is not overwritten and is named with what it is, when it was changed and by whom;
-- changes of different values both stand. A tax number counts with its kind, a country with its region. The same request has one
-- effect. The functions of the last release write as they do and leave the same notes. Rolled back.
begin;
select plan(62);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad((568700000 + n)::text, 12, '0'))::uuid
$f$;
-- runs one statement as an account and answers its value, or the refusal with its detail (its sentence where there is none)
create or replace function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.ask(p_fn text, p_user int, p_req int, p_id int, p_seen text, p_changes text, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.%s(%L, %L, %L, %L::jsonb, %L::jsonb)::text',
    p_fn, pg_temp.u(p_ws), pg_temp.u(p_id), pg_temp.u(p_req), p_seen, p_changes))
$f$;
-- saves of the supplier 501, of its terms, and of the contact 601
create or replace function pg_temp.save(p_user int, p_req int, p_seen text, p_changes text, p_ws int default 101, p_id int default 501) returns text language sql as $f$
  select pg_temp.ask('save_supplier_v2', p_user, p_req, p_id, p_seen, p_changes, p_ws)
$f$;
create or replace function pg_temp.terms(p_user int, p_req int, p_seen text, p_changes text, p_ws int default 101, p_id int default 501) returns text language sql as $f$
  select pg_temp.ask('save_supplier_terms_v2', p_user, p_req, p_id, p_seen, p_changes, p_ws)
$f$;
create or replace function pg_temp.contact(p_user int, p_req int, p_seen text, p_changes text, p_ws int default 101, p_id int default 601) returns text language sql as $f$
  select pg_temp.ask('supplier_contact_save_v2', p_user, p_req, p_id, p_seen, p_changes, p_ws)
$f$;
-- "saved", or the refusal as it is
create or replace function pg_temp.said(p text) returns text language sql immutable as $f$
  select case when p like '{%' then 'saved' else p end
$f$;
-- the values that moved, as "field=now (label) with the ones that count with it by name"
create or replace function pg_temp.moved(p text) returns text language sql immutable as $f$
  select case when p like 'ERR DK409 {%' then
    (select string_agg((x ->> 'field') || '=' || coalesce(x ->> 'now', 'nothing') || coalesce(' (' || (x ->> 'label') || ')', '')
                       || coalesce(' with ' || (x ->> 'also'), '') || ' by ' || coalesce(x ->> 'changed_by', 'nobody named')
                       || case when x ? 'changed_at' then '' else ' at no time' end, ', ' order by n)
       from jsonb_array_elements(substr(p, 11)::jsonb -> 'fields') with ordinality t(x, n)) else p end
$f$;
create or replace function pg_temp.s(k text, p_id int default 501) returns text language sql as $f$
  select to_jsonb(s) ->> k from public.suppliers s where s.id = pg_temp.u(p_id)
$f$;
create or replace function pg_temp.c(k text, p_id int default 601) returns text language sql as $f$
  select to_jsonb(c) ->> k from public.supplier_contacts c where c.id = pg_temp.u(p_id)
$f$;
-- who the note of a value names
create or replace function pg_temp.by(k text, p_notes text) returns text language sql as $f$
  select coalesce((select p.display_name from public.profiles p where p.id = (p_notes::jsonb -> k ->> 'by')::uuid), 'nobody')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'supplier-seen-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
update public.profiles set display_name = case id when pg_temp.u(1) then 'Bob' when pg_temp.u(2) then 'Ada' else display_name end
 where id in (pg_temp.u(1), pg_temp.u(2));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Supplier A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "supplyExpenses": true, "supplierContacts": true}'),
  (pg_temp.u(102), 'Supplier B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "supplyExpenses": true, "supplierContacts": true}'),
  (pg_temp.u(103), 'Supplier Off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "supplyExpenses": false, "purchases": false, "supplierContacts": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, street, postal_code, city, country_code) values
  (pg_temp.u(501), pg_temp.u(101), '1', 'Papier Durand', '1 rue Haute', '75001', 'Paris', 'FR'),
  (pg_temp.u(502), pg_temp.u(101), '2', 'Encre Petit', '', '', '', 'FR'),
  (pg_temp.u(503), pg_temp.u(102), '1', 'Other house', '', '', '', 'FR'),
  (pg_temp.u(504), pg_temp.u(103), '1', 'Off', '', '', '', 'FR');
create or replace function pg_temp.role(p_code text) returns uuid language sql as $f$
  select id from public.supplier_contact_roles where workspace_id = pg_temp.u(101) and code = p_code
$f$;
insert into public.supplier_contacts (id, workspace_id, supplier_id, name, role_id, email, phone, preferred) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(501), 'Jo', pg_temp.role('other'), 'jo@durand.test', '01', true),
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(501), 'Mia', pg_temp.role('other'), 'mia@durand.test', '02', false);

-- 1-4: different values
select is(pg_temp.said(pg_temp.save(1, 1001, '{"street": "1 rue Haute"}', '{"street": "2 rue Basse"}')), 'saved', 'one corrects the address');
select is(pg_temp.said(pg_temp.terms(2, 1002, '{"payment_term_days": null}', '{"payment_term_days": 30}')), 'saved', 'the other the payment days');
select is(pg_temp.s('street') || ' / ' || pg_temp.s('payment_term_days'), '2 rue Basse / 30', 'one corrects the address, the other the payment days: both stand');
select is(pg_temp.by('street', pg_temp.s('value_changes')) || ' / ' || pg_temp.by('payment_term_days', pg_temp.s('value_changes')), 'Bob / Ada', 'the row notes who changed which value');

-- 5-13: the same value, one typed twice, and spelling
select is(pg_temp.moved(pg_temp.save(2, 1003, '{"street": "1 rue Haute"}', '{"street": "3 rue Neuve"}')), 'street=2 rue Basse by Bob', 'the same value: the second is told what it is now and by whom');
select is(pg_temp.s('street'), '2 rue Basse', 'nothing was written');
select is(pg_temp.said(pg_temp.save(2, 1004, '{"street": "1 rue Haute"}', '{"street": " 2 rue Basse "}')), 'saved', 'the same value typed twice is no conflict');
select is(pg_temp.said(pg_temp.save(2, 1005, '{"street": "2 rue Basse"}', '{"street": "3 rue Neuve"}')), 'saved', 'after seeing it, their own value is saved');
select is(pg_temp.moved(pg_temp.save(1, 1006, '{"street": "2 rue Basse", "city": "Lyon", "name": "Papier Durand"}', '{"street": "4", "city": "Metz", "name": "Durand"}')),
  'street=3 rue Neuve by Ada, city=Paris by nobody named at no time', 'every moved value is named, in the order of the form; one nobody changed since the notes began has no name and no time');
select is(pg_temp.s('name'), 'Papier Durand', 'also the value that did not move waits');
select is(pg_temp.said(pg_temp.save(1, 1007, '{"country_code": "fr ", "subdivision": ""}', '{"country_code": "BE", "subdivision": ""}')), 'saved', 'a country read in small letters is the same country');
select is(pg_temp.said(pg_temp.save(1, 1008, '{"country_code": "BE", "subdivision": ""}', '{"country_code": " fr", "subdivision": ""}')), 'saved', 'and saved in capitals');
select is(pg_temp.s('country_code'), 'FR', 'the column holds capitals');

-- 14-21: the tax number and its kind, the country and its region
select is(pg_temp.said(pg_temp.save(1, 1010, '{"tax_id_entered": "", "tax_id_kind": "vat"}', '{"tax_id_entered": "FR 40 303 265 045", "tax_id_kind": "vat"}')), 'saved', 'a tax number is saved');
select is(pg_temp.s('tax_identifier'), 'FR40303265045', 'in its normal form beside what was typed');
select is(pg_temp.said(pg_temp.save(2, 1011, '{"tax_id_entered": "", "tax_id_kind": "vat"}', '{"tax_id_entered": "fr40303265045", "tax_id_kind": "vat"}')), 'saved', 'the same number spelt otherwise is no conflict');
select is(pg_temp.by('tax_id_entered', pg_temp.s('value_changes')), 'Bob', 'and who only spelt it otherwise did not change it');
select is(pg_temp.said(pg_temp.save(1, 1012, '{"tax_id_entered": "FR40303265045", "tax_id_kind": "vat"}', '{"tax_id_entered": "FR40303265045", "tax_id_kind": "vat_group"}')), 'saved', 'its kind is changed');
select is(pg_temp.moved(pg_temp.save(2, 1013, '{"tax_id_entered": "FR40303265045", "tax_id_kind": "vat"}', '{"tax_id_entered": "FR83404833048", "tax_id_kind": "vat"}')),
  'tax_id_entered=FR40303265045 with {"tax_id_kind": "vat_group"} by Bob', 'the number and its kind are one value: a new number does not take the changed kind with it');
select is(pg_temp.said(pg_temp.save(1, 1014, '{"country_code": "FR", "subdivision": ""}', '{"country_code": "DE", "subdivision": "BY"}')), 'saved', 'a country and its region');
select is(pg_temp.moved(pg_temp.save(2, 1015, '{"country_code": "FR", "subdivision": ""}', '{"country_code": "FR", "subdivision": "75"}')),
  'country_code=DE with {"subdivision": "BY"} by Bob', 'a region is not saved in the country somebody else chose');
select is(pg_temp.save(1, 1016, '{"tax_id_entered": ""}', '{"tax_id_entered": "1"}'), 'ERR DKX02 tax_id_kind_missing', 'one without the other is not taken');

-- 23-31: the rules a supplier has
select is(pg_temp.said(pg_temp.save(1, 1020, '{"tax_id_entered": "", "tax_id_kind": "vat"}', '{"tax_id_entered": "FR83404833048", "tax_id_kind": "vat"}', 101, 502)), 'saved', 'another supplier takes a tax number');
select is(pg_temp.save(2, 1021, '{"tax_id_entered": "FR40303265045", "tax_id_kind": "vat_group"}', '{"tax_id_entered": "FR 83 404 833 048", "tax_id_kind": "vat"}'),
  'ERR P0001 another supplier already has this tax identifier', 'a number taken meanwhile by another supplier is refused');
select is(pg_temp.save(2, 1022, '{"supplier_number": "1"}', '{"supplier_number": "2"}'), 'ERR P0001 this supplier number is already used', 'so is a supplier number');
select is(pg_temp.said(pg_temp.save(2, 1023, '{"supplier_number": "1"}', '{"supplier_number": ""}')) || ' ' || pg_temp.s('supplier_number'), 'saved 1', 'an emptied number stays the one it has');
select is(pg_temp.save(2, 1024, '{"name": "Papier Durand"}', '{"name": "  "}'), 'ERR P0001 a supplier needs a name of 1-300 characters', 'a name is needed');
select is(pg_temp.run_as(1, format('select (public.save_supplier_v2(%L, null, %L, ''{}'', ''{"name": " Neu ", "country_code": "de"}'') ->> ''supplier_number'')', pg_temp.u(101), pg_temp.u(1025))), '3', 'a new supplier has nothing seen and is given its number');
select is((select name || ' ' || country_code || ' ' || value_changes::text from public.suppliers where workspace_id = pg_temp.u(101) and supplier_number = '3'), 'Neu DE {}', 'it is stored as typed, with no note');
select is(pg_temp.run_as(1, format('select public.save_supplier_v2(%L, null, %L, ''{"name": "x"}'', ''{"name": "Neu"}'')::text', pg_temp.u(101), pg_temp.u(1026))), 'ERR DKX02 name_not_changed', 'nothing can be seen of one that is not there');
update public.suppliers set status = 'archived' where id = pg_temp.u(501);
select is(pg_temp.said(pg_temp.save(2, 1027, '{"city": "Paris"}', '{"city": "Lille"}')) || ' ' || pg_temp.s('status') || ' ' || pg_temp.s('city'), 'saved archived Lille', 'one archived meanwhile is corrected and stays archived, as today');

-- 32-38: who may, what is known
select is(pg_temp.save(3, 1030, '{"city": "Lille"}', '{"city": "Nice"}'), 'ERR DKN01 not allowed to manage suppliers', 'without the right nothing is saved');
select is(pg_temp.save(1, 1031, '{"city": ""}', '{"city": "Nice"}', 102), 'ERR DKX02 supplier_unknown', 'nor through another business');
select is(pg_temp.save(1, 1032, '{"city": ""}', '{"city": "Nice"}', 103, 504), 'ERR DKN01 supplier management is switched off in this space', 'nor with the function off');
select ok(pg_temp.terms(1, 1033, '{"order_lead_days": null}', '{"order_lead_days": 3}', 103, 504) like 'ERR %' and pg_temp.terms(3, 1034, '{"order_lead_days": null}', '{"order_lead_days": 3}') like 'ERR %'
  and pg_temp.terms(1, 1035, '{"order_lead_days": null}', '{"order_lead_days": 3}', 102) = 'ERR DKX02 supplier_unknown', 'the same for the terms');
select ok(pg_temp.contact(1, 1036, '{"phone": "01"}', '{"phone": "9"}', 103) like 'ERR %' and pg_temp.contact(3, 1037, '{"phone": "01"}', '{"phone": "9"}') like 'ERR %'
  and pg_temp.contact(1, 1038, '{"phone": "01"}', '{"phone": "9"}', 102) = 'ERR DKX02 contact_unknown', 'and for a contact');
select is(pg_temp.save(1, 1039, '{"status": "active"}', '{"status": "archived"}'), 'ERR DKX02 status_unknown', 'an unknown value is refused');
select is(pg_temp.save(1, 1040, '{}', '{"city": "Nice"}') || ' ' || pg_temp.save(1, 1041, '{"city": "Lille", "name": "x"}', '{"city": "Nice"}'),
  'ERR DKX02 city_seen_missing ERR DKX02 name_not_changed', 'seen and changed name the same values');

-- 39-42: one request
select is(pg_temp.said(pg_temp.save(1, 1050, '{"city": "Lille"}', '{"city": "Nice"}')), 'saved', 'a request');
select is(pg_temp.save(1, 1050, '{"city": "Lille"}', '{"city": "Nice"}')::jsonb ->> 'city', 'Nice', 'sent twice it answers the same and is no conflict');
select is(pg_temp.save(1, 1050, '{"city": "Lille"}', '{"city": "Brest"}'), 'ERR DKG07 this request id was already used for a different request', 'with other content it is refused');
select is(pg_temp.said(pg_temp.save(2, 1051, '{"city": "Nice"}', '{"city": "Brest"}')) || ' ' || (pg_temp.save(1, 1050, '{"city": "Lille"}', '{"city": "Nice"}')::jsonb ->> 'city') || ' ' || pg_temp.s('city'), 'saved Nice Brest', 'and later it does not undo what came after it');

-- 43-48: the terms
select is(pg_temp.moved(pg_temp.terms(1, 1060, '{"payment_term_days": null}', '{"payment_term_days": 45}')), 'payment_term_days=30 by Ada', 'the payment days moved');
select is(pg_temp.moved(pg_temp.terms(1, 1061, '{"payment_term_profile_id": null}', format('{"payment_term_profile_id": "%s"}',
  (select id from public.payment_term_profiles where workspace_id = pg_temp.u(101) and retired_at is null and id <> pg_temp.s('payment_term_profile_id')::uuid limit 1)))),
  format('payment_term_profile_id=%s (%s) by Ada', pg_temp.s('payment_term_profile_id'),
    (select coalesce(nullif(label, ''), code) from public.payment_term_profiles where id = pg_temp.s('payment_term_profile_id')::uuid)), 'the payment terms that follow the days are named with their label');
select is(pg_temp.said(pg_temp.terms(1, 1062, '{"payment_term_days": 30}', '{"payment_term_days": "30"}')), 'saved', 'days are compared as numbers');
select is(pg_temp.said(pg_temp.terms(1, 1063, '{"order_currency": ""}', '{"order_currency": "usd"}')) || ' ' || pg_temp.s('order_currency'), 'saved USD', 'a currency is stored in capitals');
select is(pg_temp.terms(1, 1064, '{"order_lead_days": null}', '{"order_lead_days": 400}') || ' ' || pg_temp.terms(1, 1065, '{"order_lead_days": null}', '{"order_lead_days": "soon"}'), 'ERR DKX02 term_invalid ERR DKX02 value_malformed', 'the rules of the terms hold');
select is(pg_temp.s('payment_term_days') || ' ' || coalesce(pg_temp.s('order_lead_days'), 'none'), '30 none', 'and nothing was written');

-- 49-55: a contact
select is(pg_temp.said(pg_temp.contact(1, 1070, '{"phone": "01"}', '{"phone": "09"}')) || ' ' || pg_temp.said(pg_temp.contact(2, 1071, '{"name": "Jo"}', '{"name": "Joe"}')) || ' ' || pg_temp.c('phone') || ' ' || pg_temp.c('name'), 'saved saved 09 Joe', 'different values of a contact both stand');
select is(pg_temp.moved(pg_temp.contact(2, 1072, '{"phone": "01"}', '{"phone": "08"}')), 'phone=09 by Bob', 'the same one is told');
select is(pg_temp.said(pg_temp.contact(1, 1073, '{"role_id": "' || pg_temp.role('other') || '"}', '{"role_id": "' || pg_temp.role('orders') || '"}')), 'saved', 'a role is changed');
select is(pg_temp.moved(pg_temp.contact(2, 1074, '{"role_id": "' || pg_temp.role('other') || '"}', '{"role_id": "' || (select id from public.supplier_contact_roles where workspace_id = pg_temp.u(101) and code not in ('other', 'orders') limit 1) || '"}')),
  format('role_id=%s (orders) by Bob', pg_temp.role('orders')), 'and named with its label');
select is(pg_temp.said(pg_temp.contact(1, 1075, '{"preferred": false}', '{"preferred": true}', 101, 602)) || ' ' || pg_temp.c('preferred') || ' ' || pg_temp.by('preferred', pg_temp.c('value_changes')), 'saved false Bob', 'preferring one frees the other, and the freed one notes by whom');
select is(pg_temp.said(pg_temp.contact(2, 1076, '{"note": ""}', '{"note": "calls back"}')) || ' ' || pg_temp.c('preferred') || ' ' || pg_temp.c('preferred', 602), 'saved false true', 'a form opened before the preferred contact changed does not take that back');
select is(pg_temp.said(pg_temp.contact(2, 1077, '{"preferred": true}', '{"preferred": false}')) || ' ' || pg_temp.c('preferred', 602), 'saved true', 'two who both free it do not meet');
update public.supplier_contacts set retired_at = now() where id = pg_temp.u(601);
select is(pg_temp.contact(2, 1078, '{"preferred": false}', '{"preferred": true}') || ' ' || pg_temp.said(pg_temp.contact(2, 1079, '{"phone": "09"}', '{"phone": "07"}')), 'ERR DKX02 preferred_retired saved', 'one retired meanwhile is not preferred, its number is still corrected');
select is(pg_temp.contact(2, 1080, '{"email": "jo@durand.test"}', '{"email": "no"}') || ' ' || pg_temp.contact(2, 1081, '{"name": "Joe"}', '{"name": ""}'), 'ERR DKX02 email_invalid ERR DKX02 name_required', 'the rules of a contact hold');
select is(pg_temp.run_as(1, format('select public.supplier_contact_save_v2(%L, null, %L, ''{}'', %L::jsonb) ->> ''name''', pg_temp.u(101), pg_temp.u(1082),
  jsonb_build_object('supplier_id', pg_temp.u(501), 'name', 'Lea', 'role_id', pg_temp.role('other')))), 'Lea', 'a new contact names its supplier');

-- 59-62: the functions of the last release
select is(pg_temp.said(pg_temp.run_as(1, format('select public.supplier_contact_save_v1(%L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(101),
  jsonb_build_object('id', pg_temp.u(602), 'phone', '55')))) || ' ' || pg_temp.by('phone', pg_temp.c('value_changes', 602)), 'saved Bob', 'the save of a contact of the last release writes without asking and leaves the note');
select is(pg_temp.said(pg_temp.run_as(2, format('select public.save_supplier_terms_v1(%L, gen_random_uuid(), %L, ''{"order_lead_days": 9}'')::text', pg_temp.u(101), pg_temp.u(501)))) || ' '
  || pg_temp.by('order_lead_days', pg_temp.s('value_changes')), 'saved Ada', 'so does that of the terms');
select is(pg_temp.run_as(2, format('select public.save_supplier(%L, %L, ''Durand'', '''', ''vat'', ''5'', ''1'', ''Rom'', ''it'', ''x'', '''')::text', pg_temp.u(101), pg_temp.u(501))), pg_temp.u(501)::text, 'so does that of the supplier');
select is(pg_temp.moved(pg_temp.save(1, 1090, '{"city": "Brest"}', '{"city": "Nantes"}')), 'city=Rom by Ada', 'and a form of this release is told');

select * from finish();
rollback;
