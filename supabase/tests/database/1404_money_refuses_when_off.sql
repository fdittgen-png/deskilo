-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A function that is switched off is refused by the server, not only hidden by the app: tax, money, services and
-- customers. The table has the shape of 1400_features_refuse_when_off.sql: every function a person calls for a switch,
-- with a valid call, and whether it refuses (works is null) or goes on working and why. With the switch on every call
-- goes through; with it off a refusing one answers DKG01 with the key of the switch, a working one still goes through,
-- and somebody without the right hears that first and learns nothing about the switch. u:xx stands for one id. Rolled back.
begin;
select plan(121);

create function pg_temp.u(p text) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-0000005472' || p)::uuid $$;
create temp table door (n int primary key, feature text, name text, who text, call text, works text);
insert into door (n, feature, name, who, call, works) values
 (1, 'vatManagement', 'set_vat_rates', 'a1',
  $c$select public.set_vat_rates('u:b1', '[{"id": "u:71", "label": "Normal", "percent": 20, "is_default": true}, {"label": "New", "percent": 10}]')$c$,
  null),
 (2, 'vatManagement', 'set_vat_rates', 'a1',
  $c$select public.set_vat_rates('u:b1', '[]')$c$,
  'it ends every rate'),
 (3, 'vatManagement', 'set_vat_rates', 'a1',
  $c$select public.set_vat_rates('u:b2', '[{"label": "Normal", "percent": 20, "is_default": true}]')$c$,
  'a business without any rate gets its first ones: the setup and the legal identity write them'),
 (4, 'vatCounterparty', 'set_member_vat_treatment', 'a1',
  $c$select public.set_member_vat_treatment('u:c2', 'exempt', 'A reason')$c$,
  null),
 (5, 'vatCounterparty', 'set_member_vat_treatment', 'a1',
  $c$select public.set_member_vat_treatment('u:c2', 'auto')$c$,
  'it takes the treatment away'),
 (6, 'salesTax', 'set_tax_exemption_certificate', 'a1',
  $c$select public.set_tax_exemption_certificate('u:b1', 'u:c2', 'resale', 'TX', 'TX-1', null, null, '')$c$,
  null),
 (7, 'salesTax', 'end_tax_exemption_certificate', 'a1',
  $c$select public.end_tax_exemption_certificate('u:72', (now() at time zone 'Europe/Paris')::date)$c$,
  'it ends a certificate'),
 (8, 'numberSequences', 'set_number_sequence', 'a1',
  $c$select public.set_number_sequence('u:b1', 'invoice', 'F-', '', 'year', 5, 'yearly')$c$,
  null),
 (9, 'vatDeclarations', 'save_vat_declaration', 'a1',
  $c$select public.save_vat_declaration('u:b1', '2025-01-01', '2025-03-31')$c$,
  null),
 (10, 'vatDeclarations', 'mark_vat_declaration_submitted', 'a1',
  $c$select public.mark_vat_declaration_submitted((select d.id from public.vat_declarations d where d.workspace_id = 'u:b1'), 'manual', 'R-1')$c$,
  'it closes a return that is saved'),
 (11, 'billingCustomers', 'billing_customer_create_once', 'a1',
  $c$select public.billing_customer_create_once('u:b1', '{"company": "New"}', 'u:f1')$c$,
  null),
 (12, 'billingCustomers', 'billing_party_save_v1', 'a1',
  $c$select public.billing_party_save_v1('u:b1', 'u:c5', '{"company": "Corrected"}')$c$,
  'it corrects a customer who is there'),
 (13, 'billingCustomers', 'save_customer_group_v1', 'a1',
  $c$select public.save_customer_group_v1('u:b1', 'u:f2', '{"code": "N", "name": "New"}')$c$,
  null),
 (14, 'billingCustomers', 'save_customer_group_v1', 'a1',
  $c$select public.save_customer_group_v1('u:b1', 'u:f2', '{"id": "u:73", "revision": 1, "code": "O", "name": "Corrected"}')$c$,
  'it corrects the group that is there'),
 (15, 'billingCustomers', 'set_customer_group_v1', 'a1',
  $c$select public.set_customer_group_v1('u:b1', 'u:c5', 'u:73')$c$,
  null),
 (16, 'billingCustomers', 'set_customer_group_v1', 'a1',
  $c$select public.set_customer_group_v1('u:b1', 'u:c5', null)$c$,
  'it takes the customer out of a group'),
 (17, 'billingCustomers', 'save_customer_address_v1', 'a1',
  $c$select public.save_customer_address_v1('u:b1', 'u:f3', 'u:c5', '{"label": "New", "street": "1 rue Neuve", "city": "Paris", "country_code": "FR"}')$c$,
  null),
 (18, 'billingCustomers', 'save_customer_address_v1', 'a1',
  $c$select public.save_customer_address_v1('u:b1', 'u:f3', 'u:c5', '{"id": "u:74", "revision": 1, "label": "Corrected"}')$c$,
  'it corrects the address that is there'),
 (19, 'onlinePayments', 'set_payment_credentials', 'a1',
  $c$select public.set_payment_credentials('u:b1', 'stripe', '{"secret_key": "synthetic"}')$c$,
  null),
 (20, 'onlinePayments', 'set_payment_credentials', 'a1',
  $c$select public.set_payment_credentials('u:b1', 'stripe', '{}')$c$,
  'it enters nothing'),
 (21, 'onlinePayments', 'clear_payment_provider', 'a1',
  $c$select public.clear_payment_provider('u:b1', 'stripe')$c$,
  'it takes the connection away'),
 (22, 'dunning', 'set_dunning_rules', 'a1',
  $c$select public.set_dunning_rules('u:b1', '{"levels": 2}')$c$,
  null),
 (23, 'dunning', 'set_dunning_rules', 'a1',
  $c$select public.set_dunning_rules('u:b1', '{}')$c$,
  'it goes back to the usual reminders'),
 (24, 'dunning', 'record_invoice_reminder', 'a1',
  $c$select public.record_invoice_reminder('u:81')$c$,
  'a person reminds by hand of any open invoice, with or without the levels'),
 (25, 'dunning', 'place_dunning_hold', 'a1',
  $c$select public.place_dunning_hold('u:81', 'dispute')$c$,
  'it holds back the reminders a person sends by hand'),
 (26, 'dunning', 'release_dunning_hold', 'a1',
  $c$select public.release_dunning_hold('u:82')$c$,
  'it ends a hold'),
 (27, 'invoicePdfTemplate', 'set_invoice_pdf_template', 'a1',
  $c$select public.set_invoice_pdf_template('u:b1', '{"header": "Old words", "reminders": [{"body": "New words"}]}')$c$,
  null),
 (28, 'invoicePdfTemplate', 'set_invoice_pdf_template', 'a1',
  $c$select public.set_invoice_pdf_template('u:b1', '{}')$c$,
  'it takes the words away'),
 (29, 'invoicePdfTemplate', 'set_invoice_pdf_template', 'a1',
  $c$select public.set_invoice_pdf_template('u:b1', '{"header": "Old words", "body": "", "footer": "", "reminders": [], "docs": {}, "address_window": "right"}')$c$,
  'the place of the address belongs to the legal identity, which writes it beside the words that are there'),
 (30, 'memberPaymentTerms', 'request_payment_terms_change', 'a1',
  $c$select public.request_payment_terms_change('u:c2', '{"payment_terms": "30 days"}')$c$,
  null),
 (31, 'memberPaymentTerms', 'request_payment_terms_change', 'a1',
  $c$select public.request_payment_terms_change('u:c2', '{}')$c$,
  'it goes back to the usual terms'),
 (32, 'services', 'create_service_v1', 'a1',
  $c$select public.create_service_v1('u:b1', 'u:f4', '{"name": "New"}')$c$,
  null),
 (33, 'services', 'record_service_charge_v1', 'a1',
  $c$select public.record_service_charge_v1('u:b1', 'u:f5', 'u:c2', 'u:75', 1, '2026-01', 500)$c$,
  null),
 (34, 'services', 'record_service_charge', 'a1',
  $c$select public.record_service_charge('u:b1', 'u:c2', 'u:75', 1, '2026-01')$c$,
  null),
 (35, 'services', 'services', 'a1',
  $c$update public.services set name = 'Corrected', active = false where id = 'u:75'$c$,
  'a service that is there is corrected and archived'),
 (36, 'carnets', 'buy_package_once', 'a2',
  $c$select public.buy_package_once('u:b1', 'u:76', 'u:f6')$c$,
  'a package raises the days of one month and is no carnet'),
 (37, 'carnets', 'buy_package', 'a2',
  $c$select public.buy_package('u:b1', 'u:76')$c$,
  'a package raises the days of one month and is no carnet'),
 (38, 'einvoiceCustomerDelivery', 'set_einvoice_credentials', 'a1',
  $c$select public.set_einvoice_credentials('u:b1', '{"customer_endpoint": "https://new.example"}')$c$,
  null),
 (39, 'einvoiceCustomerDelivery', 'set_einvoice_credentials', 'a1',
  $c$select public.set_einvoice_credentials('u:b1', '{"customer_auth_value": "synthetic"}')$c$,
  null),
 (40, 'einvoiceCustomerDelivery', 'set_einvoice_credentials', 'a1',
  $c$select public.set_einvoice_credentials('u:b1', '{"endpoint": "https://platform.example", "customer_endpoint": "https://old.example"}')$c$,
  'the platform of the authority has no such switch, and the page sends the customer''s service back as it is stored'),
 (41, 'einvoiceCustomerDelivery', 'clear_einvoice_credentials', 'a1',
  $c$select public.clear_einvoice_credentials('u:b1')$c$,
  'it takes the connection away'),
 (42, 'invoicing', 'match_invoice', 'a1',
  $c$select public.match_invoice('u:81', 'u:83', 'exact', '')$c$,
  'it closes an invoice that is open'),
 (43, 'billingCustomers', 'billing_customer_create_v1', 'a1',
  $c$select public.billing_customer_create_v1('u:b1', '{"company": "New"}')$c$,
  null),
 (44, 'invoicePdfTemplate', 'set_invoice_pdf_template_v2', 'a1',
  $c$select public.set_invoice_pdf_template_v2('u:b1', 'u:f8', '{"design::invoice": {"header": "Old words"}}', '{"design::invoice": {"header": "New words"}}')$c$,
  null);
grant select on door to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', s || '@money-off.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a9']) s;
-- a business that charges VAT, and one that has no rate yet
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, vat_id) values
 (pg_temp.u('b1'), 'Money', 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), 'vat_registered', 'FR40303265045'),
 (pg_temp.u('b2'), 'No rate', 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), 'vat_registered', 'FR40303265045');
-- the owner, and a member who buys packages
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, overage_policy) values
 (pg_temp.u('c1'), pg_temp.u('b1'), pg_temp.u('a1'), true, true, 'active', 'blocked'),
 (pg_temp.u('c2'), pg_temp.u('b1'), pg_temp.u('a2'), false, false, 'active', 'package'),
 (pg_temp.u('c3'), pg_temp.u('b2'), pg_temp.u('a1'), true, true, 'active', 'blocked');
insert into public.members (id, workspace_id, status) values (pg_temp.u('c5'), pg_temp.u('b1'), 'customer');
insert into public.billing_parties (member_id, workspace_id, company, country_code) values (pg_temp.u('c5'), pg_temp.u('b1'), 'Old', 'FR');
insert into public.vat_rates (id, workspace_id, label, percent, is_default) values (pg_temp.u('71'), pg_temp.u('b1'), 'Normal', 20, true);
insert into public.tax_exemption_certificates (id, workspace_id, member_id, kind, state, number)
values (pg_temp.u('72'), pg_temp.u('b1'), pg_temp.u('c2'), 'resale', 'NY', 'NY-1');
insert into public.customer_groups (id, workspace_id, code, name) values (pg_temp.u('73'), pg_temp.u('b1'), 'O', 'Old');
insert into public.customer_addresses (id, workspace_id, member_id, label, street, city, country_code)
values (pg_temp.u('74'), pg_temp.u('b1'), pg_temp.u('c5'), 'Old', '1 rue Vieille', 'Paris', 'FR');
insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u('75'), pg_temp.u('b1'), 'Old', 500);
insert into public.packages (id, workspace_id, name, days, price_cents) values (pg_temp.u('76'), pg_temp.u('b1'), 'Two days', 2, 3000);
insert into public.einvoice_credentials (workspace_id, provider, config)
values (pg_temp.u('b1'), 'generic', '{"customer_endpoint": "https://old.example"}');
update public.workspaces set invoice_pdf_template = '{"header": "Old words"}' where id = pg_temp.u('b1');
-- two invoices that are late, one of them on hold, and a payment that fits
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                             issuer_name, signature, issued_at)
select pg_temp.u(s), pg_temp.u('b1'), pg_temp.u('c2'), pg_temp.u('c1'), 'L-' || s, 'Late', '[]', 5000, 'EUR', 'Member', 'Money', 'Owner', 'sig',
       now() - interval '90 days' from unnest(array['81', '82']) s;
insert into public.invoice_dunning_holds (workspace_id, invoice_id, reason, placed_by) values (pg_temp.u('b1'), pg_temp.u('82'), 'dispute', pg_temp.u('a1'));
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period)
values (pg_temp.u('83'), pg_temp.u('b1'), pg_temp.u('c2'), 'credit', 'payment', 5000, 'Transfer', '2026-01');

-- Switches [p_feature] on with everything it rests on, or off alone.
create function pg_temp.switch(p_feature text, p_on boolean) returns void language sql as $$
  with recursive up(key) as (
    select p_feature
    union
    select e.parent from up join public.feature_registry_entries e on e.feature_key = up.key where e.parent is not null
  )
  update public.workspaces
     set feature_flags = coalesce(feature_flags, '{}'::jsonb)
                         || (select jsonb_object_agg(key, true) from up) || jsonb_build_object(p_feature, p_on)
   where id in (pg_temp.u('b1'), pg_temp.u('b2'));
$$;

-- What [p_call] answers to the person [p_who]: ok, or the code and the detail. Whatever it did is taken back unless [p_keep].
create function pg_temp.answer(p_call text, p_who text, p_keep boolean default false) returns text language plpgsql as $$
declare v_code text; v_detail text; v_message text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    set local role authenticated;
    execute regexp_replace(p_call, 'u:([0-9a-f]{2})', '00000000-0000-4000-8000-0000005472\1', 'g');
    if p_keep then
      reset role;
      return 'ok';
    end if;
    raise exception 'taken back' using errcode = 'ZZ001';
  exception when others then
    get stacked diagnostics v_code = returned_sqlstate, v_detail = pg_exception_detail, v_message = message_text;
  end;
  if v_code = 'ZZ001' then return 'ok'; end if;
  return v_code || ' ' || case when v_code = 'DKG01' then v_detail else v_message end;
end;
$$;

-- The answer of the row [p_n] with its switch on or off, to the one it is meant for or to [p_who].
create function pg_temp.door_answer(p_n int, p_on boolean, p_who text default null) returns text language plpgsql as $$
declare d door; v_answer text;
begin
  select * into d from door where n = p_n;
  perform pg_temp.switch(d.feature, p_on);
  v_answer := pg_temp.answer(d.call, coalesce(p_who, d.who));
  perform pg_temp.switch(d.feature, true);
  return v_answer;
end;
$$;
-- the return that is saved
do $$ begin perform pg_temp.switch('vatDeclarations', true); perform pg_temp.answer($c$select public.save_vat_declaration('u:b1', '2025-10-01', '2025-12-31')$c$, 'a1', true); end $$;

select ok(not exists (select 1 from door d
                       where not exists (select 1 from public.feature_registry_entries e where e.feature_key = d.feature)),
  'every switch of the table is a switch');

-- the control: a valid call goes through while the switch is on
select is(pg_temp.door_answer(n, true), 'ok', feature || ' on: ' || name || ' goes through (' || n || ')') from door order by n;

-- switched off
select is(pg_temp.door_answer(n, false),
          case when works is null then 'DKG01 ' || jsonb_build_object('feature', feature)::text else 'ok' end,
          feature || ' off: ' || name || case when works is null then ' refuses' else ' works: ' || works end
            || ' (' || n || ')')
  from door order by n;

-- somebody from outside hears what they heard before, never that the function is off
select ok(pg_temp.door_answer(n, false, 'a9') not like 'ok%' and pg_temp.door_answer(n, false, 'a9') not like 'DKG01%',
          feature || ' off: ' || name || ' says nothing about the switch to somebody from outside (' || n || ')')
  from door where works is null order by n;

-- a new business gets its first rates whatever is off, also beside the rates a template brought
create function pg_temp.opens(p_rates_there boolean) returns text language plpgsql as $$
declare v_kind public.business_kinds; v uuid; v_template uuid;
begin
  select * into v_kind from public.business_kinds where code = 'studio';
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a1'), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  if p_rates_there then
    perform pg_temp.switch('workspaceLibrary', true);
    v_template := public.save_workspace_as_template(pg_temp.u('b1'), 'money_off', 'With a rate');
  end if;
  v := (public.create_business_v1(gen_random_uuid(), 'New', 'FR', 'EUR', 'Europe/Paris', 'prod', false, v_template, '{"vatManagement": false}',
    jsonb_build_object('kind', v_kind.code, 'more_kinds', '', 'profile_version', v_kind.profile_version, 'profile_digest', v_kind.profile_digest,
                       'flags', v_kind.feature_profile || '{"vatManagement": false}'),
    null, '{"regime": "vat_registered", "rates": [{"label": "Standard", "percent": 20, "category": "S", "is_default": true}]}') ->> 'workspace_id')::uuid;
  return concat_ws(' ', public.feature_effective(v, 'vatManagement')::text, (select count(*) from public.vat_rates r where r.workspace_id = v),
                   (select r.label from public.vat_rates r where r.workspace_id = v and r.is_default),
                   coalesce(nullif(current_setting('deskilo.first_vat_rates', true), ''), 'closed'));
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;
select is(pg_temp.opens(false), 'false 1 Standard closed', 'vatManagement off: a new business gets its first rates');
select is(pg_temp.opens(true), 'false 2 Standard closed', 'vatManagement off: also where its template brought one');

-- the numbering goes on while nobody may change it, also for a series that has no row yet
select pg_temp.switch('numberSequences', false);
select isnt(public.next_document_number(pg_temp.u('b1'), 'invoice'), null, 'numberSequences off: a document still gets its number');
select ok(exists (select 1 from public.number_sequences where workspace_id = pg_temp.u('b1') and journal = 'invoice'),
  'numberSequences off: the series makes its row');
-- the assistant changes it through the same function
create function pg_temp.assistant_series() returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a1'), 'role', 'authenticated')::text, true);
  return public.mcp_op_set_number_sequence(jsonb_populate_record(null::public.mcp_call_context, jsonb_build_object('workspace_id', pg_temp.u('b1'))),
    '{"journal": "invoice", "prefix": "F-"}') ->> 'status';
exception when others then
  return sqlstate;
end;
$$;
select is(pg_temp.assistant_series(), 'DKG01', 'numberSequences off: the assistant changes no series');
select pg_temp.switch('numberSequences', true);
select is(pg_temp.assistant_series(), 'completed', 'numberSequences on: the assistant changes a series');

-- customers from a file have a switch of their own; the exemption is for the line, not for what follows
create function pg_temp.from_file() returns text language plpgsql as $$
declare v_batch uuid; v jsonb;
begin
  perform pg_temp.switch('dataTakeOn', true);
  perform pg_temp.switch('billingCustomers', false);
  perform pg_temp.answer(format($c$select public.take_on_stage_v1('u:b1', 'u:f7', 'customers', 'file.csv', %L, '[{"key": "C-1", "company": "From a file"}]')$c$,
                                repeat('a', 64)), 'a1', true);
  select id into v_batch from public.take_on_batches where workspace_id = pg_temp.u('b1');
  perform pg_temp.answer(format('select public.take_on_check_v1(%L, %L)', pg_temp.u('b1'), v_batch), 'a1', true);
  perform pg_temp.answer(format('select public.take_on_apply_v1(%L, %L)', pg_temp.u('b1'), v_batch), 'a1', true);
  return concat_ws(' ', (select count(*) from public.billing_parties where workspace_id = pg_temp.u('b1') and company = 'From a file'),
                   coalesce(nullif(current_setting('deskilo.customer_from_file', true), ''), 'closed'));
end;
$$;
select is(pg_temp.from_file(), '1 closed', 'billingCustomers off: a customer from a file is still written');
select is(pg_temp.answer((select call from door where n = 11), 'a1'), 'DKG01 {"feature": "billingCustomers"}',
  'billingCustomers off: once the file is written, a customer by hand still refuses');
select ok(not has_function_privilege('authenticated', 'public.billing_customer_make(uuid, jsonb, text)', 'execute'),
  'the inner function that writes a customer is called by the server only');
select pg_temp.switch('billingCustomers', true);

-- an order to a supplier makes its item where it is written, with or without the catalogue of the services
select pg_temp.switch('purchaseOrders', true);
select pg_temp.switch('services', false);
select is(pg_temp.answer((select call from door where name = 'create_service_v1'), 'a1'), 'ok', 'services off, orders to suppliers on: the order makes its item');
select pg_temp.switch('services', true);

-- terms that were asked for while the switch was on are still decided, and applied
select pg_temp.switch('memberPaymentTerms', false);
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
values (pg_temp.u('e1'), pg_temp.u('b1'), 'payment_terms_change', 'submitted', pg_temp.u('c1'), pg_temp.u('c2'),
        jsonb_build_object('member_id', pg_temp.u('c2'), 'before', '{}'::jsonb, 'after', '{"payment_terms": "30 days"}'::jsonb), 'pending');
select lives_ok($$update public.events set status = 'confirmed' where id = pg_temp.u('e1')$$, 'memberPaymentTerms off: a change that waits can be decided');
select is((select payment_terms ->> 'payment_terms' from public.members where id = pg_temp.u('c2')), '30 days',
  'memberPaymentTerms off: the decided change is applied');

select * from finish();
rollback;
