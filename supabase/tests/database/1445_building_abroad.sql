-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Work on a building is taxed where the building stands. A French business that works on a building in Germany never puts French VAT on
-- the line by itself: it says first that the customer owes the VAT there. The cases of the rule below are the app's too:
-- test/features/money/building_vat_test.dart runs every building_vat_category(...) line of this file through buildingVat. Rolled back.
begin;
select plan(83);

-- ── the rule: '' as before, a category, or in small letters what is still to be said ──
select is(public.building_vat_category('auto','vat_registered','FR','DE',true,true,'business'), 'AE', 'judged, a business, both in the Union: reverse charge');
select is(public.building_vat_category('auto','vat_registered','FR','CH',true,true,'business'), 'G', 'a building outside the Union: G');
select is(public.building_vat_category('auto','vat_registered','CH','DE',true,true,'business'), 'G', 'a seller outside the Union: G');
select is(public.building_vat_category('auto','vat_registered','FR','EL',true,true,'business'), 'AE', 'EL is Greece');
select is(public.building_vat_category('auto','vat_registered','GR','EL',true,false,'business'), '', 'GR and EL are one country');
select is(public.building_vat_category('auto','vat_registered','FR','DE',true,false,'business'), 'place_vat', 'not judged: asked');
select is(public.building_vat_category('auto','vat_registered','FR','DE',true,false,'consumer'), 'place_vat', 'not judged, a consumer: asked the same');
select is(public.building_vat_category('auto','vat_registered','FR','DE',true,true,'consumer'), 'place_vat_buyer', 'a consumer owes no VAT there');
select is(public.building_vat_category('auto','vat_registered','FR','DE',true,true,'unknown'), 'place_vat_buyer', 'nobody said that the customer is a business');
select is(public.building_vat_category('auto','vat_registered','FR','XX',false,true,'business'), 'place_country', 'no country');
select is(public.building_vat_category('auto','vat_registered','FR','fr',true,false,'consumer'), '', 'at home: as before');
select is(public.building_vat_category('auto','vat_registered','FR','',false,false,'business'), '', 'no place: as before');
select is(public.building_vat_category('domestic','vat_registered','FR','DE',true,false,'business'), 'place_vat', 'domestic is asked abroad as auto is');
select is(public.building_vat_category('domestic','vat_registered','FR','DE',true,true,'business'), 'AE', 'domestic, judged, inside the Union');
select is(public.building_vat_category('domestic','vat_registered','FR','CH',true,true,'business'), 'G', 'domestic, judged, outside the Union');
select is(public.building_vat_category('domestic','vat_registered','FR','DE',true,true,'consumer'), 'place_vat_buyer', 'domestic, for a consumer');
select is(public.building_vat_category('domestic','vat_registered','FR','XX',false,true,'business'), 'place_country', 'domestic, no country');
select is(public.building_vat_category('domestic','vat_registered','FR','fr',true,true,'business'), '', 'domestic, at home: as before');
select is(public.building_vat_category('reverse_charge','vat_registered','FR','DE',true,true,'business'), '', 'reverse charge decides, judged or not');
select is(public.building_vat_category('export','vat_registered','FR','DE',true,true,'business'), '', 'export decides, judged or not');
select is(public.building_vat_category('exempt','vat_registered','FR','DE',true,true,'business'), '', 'exempt decides, judged or not');
select is(public.building_vat_category('reverse_charge','vat_registered','FR','DE',true,false,'consumer'), '', 'reverse charge, set by hand, decides');
select is(public.building_vat_category('export','vat_registered','FR','CH',true,false,'business'), '', 'export, set by hand, decides');
select is(public.building_vat_category('exempt','vat_registered','FR','XX',false,false,'business'), '', 'exempt, set by hand, decides');
select is(public.building_vat_category('auto','exempt','FR','DE',true,false,'business'), '', 'an exempt seller is asked nothing');
select is(public.building_vat_category('auto','not_subject','FR','XX',false,false,'consumer'), '', 'a seller outside the scope is asked nothing');

-- ── a French business, a second one without VAT, and their customers ──
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001446' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(n int, more jsonb default '{"aal": "aal2"}') returns void language sql as $f$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || more)::text, true);
$f$;
-- what the operation answers, or the code and the detail (without one, the sentence) of its refusal
create function pg_temp.got(op text, data jsonb) returns text language plpgsql as $f$
declare
  sentence text;
  detail text;
begin
  return public.project_work_v1(pg_temp.u(101), op, data)::text;
exception when others then
  get stacked diagnostics sentence = message_text, detail = pg_exception_detail;
  return sqlstate || ' ' || coalesce(nullif(detail, ''), sentence);
end
$f$;
-- a project as an app sends it, without a word of the building
create function pg_temp.project(n int, more jsonb default '{}', customer int default 205) returns jsonb language sql stable as $f$
  select jsonb_build_object('id', pg_temp.u(n), 'customer', pg_temp.u(customer), 'title', 'Building ' || n, 'starts', '2026-01-05') || more
$f$;
-- how the project stands: its kind of service, the country and the word about the VAT, as the book reads them
create function pg_temp.stands(n int) returns text language sql volatile as $f$
  select concat_ws(' ', p ->> 'supply', coalesce(p ->> 'place_country', '-'), coalesce(p ->> 'place_vat_reviewed', '-'))
    from jsonb_array_elements(public.project_work_v1(pg_temp.u(101), 'projects', '{}') -> 'projects') p where p ->> 'id' = pg_temp.u(n)::text
$f$;
-- a line typed by hand, 100.00 before VAT
create function pg_temp.line(more jsonb) returns jsonb language sql volatile as $f$
  select '{"description": "Work", "quantity": "1", "unit_price": "100", "basis": "net", "base_quantity": "1", "supply": "property",
    "unit": {"code": "hour", "label": "h", "un_ece_code": "HUR"}}'::jsonb || jsonb_build_object('line_id', gen_random_uuid()) || more
$f$;
-- the lines of an invoice: the category, the rate and the country kept on each
create function pg_temp.lines_of(p_invoice uuid) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', l ->> 'vat_category', trim_scale((l ->> 'vat_percent')::numeric), l #>> '{commercial,place_country}'), ', ' order by o)
    from public.invoices i, jsonb_array_elements(i.lines) with ordinality t(l, o) where i.id = p_invoice
$f$;
-- issues an invoice with these lines and says what stands on it, or what is missing, in which case nothing of it stays
create function pg_temp.sold(customer int, more jsonb[], w int default 101) returns text language plpgsql as $f$
declare
  sale jsonb;
  detail text;
begin
  sale := public.save_standalone_invoice_draft_v1(pg_temp.u(w), null, null, pg_temp.u(customer), public.workspace_today(pg_temp.u(w)), public.workspace_today(pg_temp.u(w)) + 30, '', '',
    (select jsonb_agg(pg_temp.line(m) order by o) from unnest(more) with ordinality t(m, o)));
  sale := public.issue_standalone_invoice_v1(pg_temp.u(w), (sale ->> 'draft_id')::uuid, (sale ->> 'revision')::int, gen_random_uuid());
  return pg_temp.lines_of((sale ->> 'invoice_id')::uuid);
exception when sqlstate 'DKI01' then
  get stacked diagnostics detail = pg_exception_detail;
  return detail;
end
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'building1445-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id, legal_id,
                               street, city, postal_code, address)
select pg_temp.u(n), 'Building ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "supplyClassification": true, "vatManagement": true, "invoiceCreditNotes": true}',
   r, i, '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'vat_registered', 'FR40303265045'), (102, 'not_subject', '')) x(n, r, i);
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
-- the VAT of an invoice is due on its day, so the return below reads every invoice without a payment
update public.workspaces set invoice_legal = coalesce(invoice_legal, '{}') || '{"vat_exigibility": "invoice"}' where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, customer_capacity) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', null),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01', null),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', null),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01', 'business'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active', '2026-01-01', 'consumer'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'active', '2026-01-01', 'business'),
  (pg_temp.u(208), pg_temp.u(102), pg_temp.u(8), false, false, 'active', '2026-01-01', 'business'),
  (pg_temp.u(209), pg_temp.u(101), pg_temp.u(9), false, false, 'active', '2026-01-01', null);
insert into public.profiles (id, display_name, first_name, last_name, company, street, postal_code, city, country_code, vat_id)
select pg_temp.u(n), 'Kunde ' || n, 'Synthetic', 'Kunde', case when n in (5, 7, 8) then 'Kunde GmbH' else '' end, '1 Teststraße', '10115', 'Berlin', 'DE',
   case when n in (5, 7, 8) then 'DE123456789' else '' end from generate_series(4, 9) n
  on conflict (id) do update set display_name = excluded.display_name, first_name = excluded.first_name, last_name = excluded.last_name,
    company = excluded.company, street = excluded.street, postal_code = excluded.postal_code, city = excluded.city,
    country_code = excluded.country_code, vat_id = excluded.vat_id;
update public.members set vat_treatment = 'domestic' where id = pg_temp.u(207);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(301), pg_temp.u(101), 'Standard', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
do $$ begin perform pg_temp.act_as(1); end $$;

-- ── a line typed by hand ──
select is(pg_temp.sold(205, array['{"place_country": "DE"}'::jsonb]), 'line_1_place_vat', 'a building in Germany: never French VAT by itself, the treatment is asked');
select is(pg_temp.sold(206, array['{}'::jsonb, '{"place_country": "DE", "place_vat_reviewed": false}']), 'line_2_place_vat', 'asked of the line it is about');
select is(pg_temp.sold(205, array['{"place_country": "DE", "place_vat_reviewed": true}'::jsonb]), 'AE 0 DE', 'judged, for a business: reverse charge, and the country stays on the line');
select is(pg_temp.sold(205, array['{"place_country": " de ", "place_vat_reviewed": true}'::jsonb]), 'AE 0 DE', 'the country in any writing');
select is(pg_temp.sold(205, array['{"place_country": "EL", "place_vat_reviewed": true}'::jsonb]), 'AE 0 GR', 'EL is kept as Greece');
select is(pg_temp.sold(205, array['{"place_country": "CH", "place_vat_reviewed": true}'::jsonb]), 'G 0 CH', 'a building in Switzerland: G, without VAT');
select is(pg_temp.sold(206, array['{"place_country": "DE", "place_vat_reviewed": true}'::jsonb]), 'line_1_place_vat_buyer', 'a consumer: a registration there would be needed');
select is(pg_temp.sold(209, array['{"place_country": "DE", "place_vat_reviewed": true}'::jsonb]), 'line_1_place_vat_buyer', 'a customer nobody called a business: the same');
select is(pg_temp.sold(205, array['{"place_country": "XX", "place_vat_reviewed": true}'::jsonb]), 'line_1_place_country', 'a place that is no country');
select is(pg_temp.sold(205, array['{"place_country": "FR"}'::jsonb]), 'S 20', 'a building at home: French VAT, and nothing more on the line');
select is(pg_temp.sold(205, array['{}'::jsonb]), 'S 20', 'no place: French VAT as before');
select is(pg_temp.sold(206, array['{"place_country": "", "place_vat_reviewed": true}'::jsonb]), 'S 20', 'an empty place is none');
select is(pg_temp.sold(206, array['{"supply": "general", "place_country": "DE"}'::jsonb]), 'S 20', 'a general service has no building: its place is ignored');
select is(pg_temp.sold(207, array['{}'::jsonb]), 'S 20', 'a customer set to domestic: home VAT at home');
select is(pg_temp.sold(207, array['{"place_country": "DE"}'::jsonb]), 'line_1_place_vat', 'and abroad the treatment is asked');
select is(pg_temp.sold(207, array['{}'::jsonb, '{"place_country": "DE", "place_vat_reviewed": true}', '{"place_country": "CH"}']), 'line_3_place_vat', 'of the line nobody has judged yet, by its number');
select is(pg_temp.sold(207, array['{}'::jsonb, '{"place_country": "DE", "place_vat_reviewed": true}', '{"place_country": "CH", "place_vat_reviewed": true}']), 'S 20, AE 0 DE, G 0 CH',
  'both judged: home VAT on the first line alone, each other line with its own place');
select is(pg_temp.sold(207, array['{"place_country": "XX"}'::jsonb]), 'line_1_place_country', 'there too a word that is no country is refused');
select ok(pg_temp.sold(208, array['{"place_country": "DE"}'::jsonb], 102) ~ '^[A-Z]+ 0 DE$', 'a seller without VAT is asked nothing');
select is(pg_temp.sold(205, array['{}'::jsonb, '{"place_country": "DE", "place_vat_reviewed": true}']), 'S 20, AE 0 DE', 'home and abroad on one invoice, each line by its own place');
update public.members set vat_treatment = 'reverse_charge' where id = pg_temp.u(207);
select is(pg_temp.sold(207, array['{"place_country": "DE"}'::jsonb]), pg_temp.sold(207, array['{}'::jsonb]), 'reverse charge, set on the customer, is answered as without a place');

-- ── what the totals ask about the other lines is still asked ──
select is(pg_temp.sold(205, array['{"supply": "general"}'::jsonb, '{"place_country": "DE", "place_vat_reviewed": true}']), 'vat_treatment_unreviewed',
  'a general service under reverse charge beside it is asked about as before');
update public.workspaces set feature_flags = feature_flags || '{"viesVerification": true}' where id = pg_temp.u(101);
select is(pg_temp.sold(205, array['{"supply": "general"}'::jsonb, '{"place_country": "CH", "place_vat_reviewed": true}']), 'vies_unverified',
  'that service waits for the check of the number');
select is(pg_temp.sold(205, array['{"place_country": "DE", "place_vat_reviewed": true}'::jsonb]), 'AE 0 DE', 'the building does not: it is no service of the EC sales list');
update public.profiles set vat_id = '' where id = pg_temp.u(5);
select is(pg_temp.sold(205, array['{"place_country": "DE", "place_vat_reviewed": true}'::jsonb]), 'buyer_vat_id', 'under reverse charge the number of the customer stands on the invoice');
update public.profiles set vat_id = 'DE123456789' where id = pg_temp.u(5);

-- ── the project keeps the two facts ──
select is(pg_temp.got('create', pg_temp.project(401, '{"supply": "property", "place_country": "de", "place_vat_reviewed": false}')), '{}', 'a project with a building in Germany');
select is(pg_temp.stands(401), 'property DE false', 'the book reads both facts');
select is(pg_temp.got('create', pg_temp.project(402, '{"supply": "property"}')), '{}', 'an app of the last release creates one without them');
select is(pg_temp.stands(402), 'property - -', 'and the country is that of the business');
select is(pg_temp.got('create', pg_temp.project(403, '{"supply": "property", "place_country": "XX"}')), 'DKG11 {"field": "place_country", "reason": "unknown"}', 'an unknown country');
select is(pg_temp.got('create', pg_temp.project(403, '{"supply": "general", "place_country": "DE"}')), 'DKG11 {"field": "place_country", "reason": "unexpected"}', 'a general service has no building');
select is(pg_temp.got('create', pg_temp.project(403, '{"place_country": "DE"}')), 'DKG11 {"field": "place_country", "reason": "unexpected"}', 'nor has a project of no named kind');
select is(pg_temp.got('update', pg_temp.project(401, '{"supply": "property", "title": "Dachstuhl"}')), '{}', 'an app of the last release saves the project');
select is(pg_temp.stands(401), 'property DE false', 'and what it does not know stays');
select is(pg_temp.got('update', pg_temp.project(401, '{"place_vat_reviewed": true}')) || pg_temp.stands(401), '{}property DE true', 'the VAT there is judged');
select is(pg_temp.got('update', pg_temp.project(401, '{"place_country": "AT"}')) || pg_temp.stands(401), '{}property AT -', 'another country is judged anew');
select is(pg_temp.got('update', pg_temp.project(401, '{"place_vat_reviewed": true}')) || pg_temp.stands(401), '{}property AT true', 'judged for this customer');
select is(pg_temp.got('update', pg_temp.project(401, '{}', 207)) || pg_temp.stands(401), '{}property AT -', 'another customer is judged anew');
select is(pg_temp.got('update', pg_temp.project(401, '{"place_vat_reviewed": true}')) || pg_temp.stands(401), '{}property AT true', 'a word sent with another customer is kept');
select is(pg_temp.got('update', pg_temp.project(401, '{"title": "Dachstuhl"}')) || pg_temp.stands(401), '{}property AT true', 'a save that changes none of the three leaves the word');
select ok(pg_temp.got('update', pg_temp.project(401, '{"supply": "general", "place_country": ""}')) = '{}' and pg_temp.got('update', pg_temp.project(401, '{"place_vat_reviewed": true}')) = '{}'
  and pg_temp.got('update', pg_temp.project(401, '{"supply": "property"}')) = '{}' and pg_temp.stands(401) = 'property - -', 'another kind of service is judged anew');
select is(pg_temp.got('update', pg_temp.project(401, '{"place_country": "AT"}')) || pg_temp.stands(401), '{}property AT -', 'and the country is said again');
select is(pg_temp.got('update', pg_temp.project(402, '{"supply": "general", "place_country": "DE"}')), 'DKG11 {"field": "place_country", "reason": "unexpected"}', 'refused on a save too');
do $$ begin perform pg_temp.act_as(4); end $$;
select is(pg_temp.got('update', pg_temp.project(401, '{"place_country": "DE"}')), 'P0001 admins may not issue invoices here', 'who may not issue invoices is refused as before');
do $$ begin perform pg_temp.act_as(1); end $$;
select is(pg_temp.stands(401), 'property AT -', 'and changed nothing');

-- ── from the project to the invoice and its credit note ──
do $$ begin
  perform public.project_work_v1(pg_temp.u(101), 'update', pg_temp.project(401, '{"place_country": "DE", "place_vat_reviewed": false}'));
  perform public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(500 + n), 'project', pg_temp.u(400 + n), 'kind', 'Time',
    'label', 'Roof', 'day', '2026-03-10', 'minutes', 60, 'sell', 90)) from generate_series(1, 2) n;
end $$;
create temporary table made (n int, sale jsonb, invoice uuid);
insert into made (n, sale) select n, public.project_work_v1(pg_temp.u(101), 'invoice', jsonb_build_object('project', pg_temp.u(400 + n), 'request_id', pg_temp.u(600 + n)))
  from generate_series(1, 2) n;
create function pg_temp.drafted(p int) returns text language sql stable as $f$
  select concat_ws(' ', l ->> 'supply', coalesce(l ->> 'place_country', '-'), coalesce(l ->> 'place_vat_reviewed', '-'))
    from made m join public.standalone_invoice_drafts d on d.id = (m.sale ->> 'draft_id')::uuid, jsonb_array_elements(d.lines) l where m.n = p
$f$;
select is(pg_temp.drafted(1), 'property DE false', 'the line of the draft carries the two facts of its project');
select is(pg_temp.drafted(2), 'property - -', 'at home the line is as it was');
-- the draft is judged by the person who checks it, then issued and credited
do $$
declare
  d public.standalone_invoice_drafts;
  answer jsonb;
begin
  select x.* into d from public.standalone_invoice_drafts x join made m on m.n = 1 and x.id = (m.sale ->> 'draft_id')::uuid;
  answer := public.save_standalone_invoice_draft_v1(d.workspace_id, d.id, d.revision, d.subject_member_id, d.service_date, public.workspace_today(d.workspace_id) + 30, '', '',
    (select jsonb_agg(l || '{"place_vat_reviewed": true}') from jsonb_array_elements(d.lines) l));
  update made set invoice = (public.issue_standalone_invoice_v1(d.workspace_id, d.id, (answer ->> 'revision')::int, gen_random_uuid()) ->> 'invoice_id')::uuid where n = 1;
end $$;
select is(pg_temp.lines_of((select invoice from made where n = 1)), 'AE 0 DE', 'judged on the draft, the work is invoiced without VAT');
do $$
declare
  i public.invoices;
begin
  select x.* into i from public.invoices x join made m on m.n = 1 and m.invoice = x.id;
  perform public.issue_invoice_credit_note_v1(i.workspace_id, i.id, gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', '0.5')), 'half the work');
end $$;
select is((select pg_temp.lines_of(i.id) from public.invoices i where i.workspace_id = pg_temp.u(101) and i.total_cents < 0), 'AE 0 DE', 'its credit note has its category and its place');

-- the project moves on: what was invoiced stands as it was issued
create temporary table issued as select i.id, to_jsonb(i) as was from public.invoices i where i.workspace_id = pg_temp.u(101);
select is(pg_temp.got('update', pg_temp.project(401, '{"place_country": "CH"}', 207)) || pg_temp.stands(401), '{}property CH -', 'the project gets another customer and another country');
select is((select count(*) from issued s join public.invoices i on i.id = s.id where to_jsonb(i) is distinct from s.was), 0::bigint, 'no invoice issued before changes with it');

-- ── the VAT return of what was invoiced above ──
-- the rows of the return: category, rate and net, the sum of the documents of each
create function pg_temp.returned() returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', r.category, r.percent, r.net), ', ' order by r.category)
    from (select v.category, v.percent, sum(v.net_cents) as net
            from public.compute_vat_return(pg_temp.u(101), public.workspace_today(pg_temp.u(101)) - 40, public.workspace_today(pg_temp.u(101))) v group by 1, 2) r
$f$;
-- what the lines themselves say, the work abroad apart
create function pg_temp.invoiced() returns text language sql stable as $f$
  select string_agg(concat_ws(' ', r.category, r.percent, r.net), ', ' order by r.category)
    from (select case when l #>> '{commercial,place_country}' is not null and l ->> 'vat_category' in ('AE', 'G') then 'abroad' else l ->> 'vat_category' end as category,
                 trim_scale((l ->> 'vat_percent')::numeric) as percent, sum((l #>> '{commercial,amounts,net_minor}')::bigint) as net
            from public.invoices i, jsonb_array_elements(i.lines) l where i.workspace_id = pg_temp.u(101) group by 1, 2) r
$f$;
select is(pg_temp.returned(), pg_temp.invoiced(), 'the return keeps the work abroad apart, the credit note taken off');
select ok(pg_temp.returned() ~ 'abroad 0 [1-9]\d+', 'and it is there');
select is((select string_agg(x ->> 'category', ',' order by x ->> 'category') from public.vat_return_summary(pg_temp.u(101), public.workspace_today(pg_temp.u(101)) - 40, public.workspace_today(pg_temp.u(101))) s, jsonb_array_elements(s.lines) x where x ->> 'category' in ('AE', 'G')),
  (select string_agg(distinct l ->> 'vat_category', ',') from public.invoices i, jsonb_array_elements(i.lines) l where i.workspace_id = pg_temp.u(101) and l ->> 'vat_category' in ('AE', 'G') and l #>> '{commercial,place_country}' is null),
  'no row of the return says AE or G for it');
select is((select s.total_net_cents::bigint from public.vat_return_summary(pg_temp.u(101), public.workspace_today(pg_temp.u(101)) - 40, public.workspace_today(pg_temp.u(101))) s),
  (select sum((l #>> '{commercial,amounts,net_minor}')::bigint)::bigint from public.invoices i, jsonb_array_elements(i.lines) l
    where i.workspace_id = pg_temp.u(101) and not public.invoice_line_abroad(l)), 'the total of the return leaves it out');
select ok(not has_function_privilege('authenticated', 'public.invoice_line_abroad(jsonb)', 'execute'), 'nobody calls the test of a line from outside');

select ok(not has_function_privilege('authenticated', 'public.building_vat_category(text,text,text,text,boolean,boolean,text)', 'execute'), 'nobody calls the rule from outside');

select * from finish();
rollback;
