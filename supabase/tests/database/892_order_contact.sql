-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order names the person to talk to at its customer (1250): the header key `contact`, a copy {contact_id, name,
-- email, phone}. Naming one of the customer's contacts copies that contact as it is at the save; a contact of another
-- customer is refused; a person typed without an id is kept as typed. The confirmation freezes the copy with the header,
-- so the contact edited, retired or erased later moves no confirmed order. Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508920' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordercontact' || n || '@example.test', '', now(), now(), now() from generate_series(1, 1) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order contact 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.lines() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '12', 'unit_price', '24',
    'basis', 'net', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- saves the draft of order p_o (null: a new order of customer p_c) at version p_v with header p_h, as the issuer
create function pg_temp.save(p_c text, p_o uuid, p_v int, p_h jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, 'PO-12', 'Aprons', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_o, p_v, current_setting(p_c), pg_temp.lines(), p_h))
$$;
create function pg_temp.order_of(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'order_id')::uuid end
$$;
-- the contact revision p_rev of order p_o names, as stored; null when it names none
create function pg_temp.contact(p_o uuid, p_rev int) returns jsonb language sql as $$
  select header -> 'contact' from public.customer_order_revisions where order_id = p_o and revision = p_rev
$$;
create function pg_temp.read(p_o uuid) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb
$$;
create function pg_temp.save_contact(p_req int, p_c jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.customer_contact_save_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_c))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('oc.a', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform set_config('oc.b', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Maison Bleue", "street": "2 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform set_config('c.a', pg_temp.save_contact(501, jsonb_build_object('subject_id', current_setting('oc.a'),
    'name', 'Ines Garnier', 'email', 'ines@lumi.test', 'phone', '+33 4 67 00 00 01', 'note', 'Mornings only'))::jsonb ->> 'id', false);
  perform set_config('c.a2', pg_temp.save_contact(502, jsonb_build_object('subject_id', current_setting('oc.a'),
    'name', 'Paul Roux', 'email', 'paul@lumi.test'))::jsonb ->> 'id', false);
  perform set_config('c.b', pg_temp.save_contact(503, jsonb_build_object('subject_id', current_setting('oc.b'),
    'name', 'Bruno Morel', 'email', 'bruno@bleue.test'))::jsonb ->> 'id', false);
end $setup$;

-- ── a contact of the customer, copied as it is ──
select set_config('o.a', pg_temp.order_of(pg_temp.save('oc.a', null, null, jsonb_build_object('contact',
  jsonb_build_object('contact_id', current_setting('c.a'), 'name', 'Whoever', 'email', 'whoever@elsewhere.test'))))::text,
  false);
select is(pg_temp.contact(current_setting('o.a')::uuid, 1),
  jsonb_build_object('contact_id', current_setting('c.a'), 'name', 'Ines Garnier', 'email', 'ines@lumi.test',
                     'phone', '+33 4 67 00 00 01'),
  'an order naming a contact of its customer holds a copy of that contact, whatever else was sent');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,header,contact,name}', 'Ines Garnier',
  'its JSON says the contact in the revision''s header');

-- ── CT-5: another customer's contact refused; a person typed without an id kept ──
select is(pg_temp.refusal(pg_temp.save('oc.a', current_setting('o.a')::uuid, 1, jsonb_build_object('contact',
  jsonb_build_object('contact_id', current_setting('c.b'), 'name', 'Bruno Morel')))), 'DKQ06 contact_id',
  'a contact of another customer is refused');
select is(pg_temp.contact(current_setting('o.a')::uuid, 1) ->> 'name', 'Ines Garnier', 'and the draft keeps its contact');
select is(pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 1, jsonb_build_object('contact',
  jsonb_build_object('name', ' Marc Dubois ', 'email', 'marc@lumi.test')))), 'ok', 'a person typed without an id');
select is(pg_temp.contact(current_setting('o.a')::uuid, 1),
  jsonb_build_object('contact_id', null, 'name', 'Marc Dubois', 'email', 'marc@lumi.test', 'phone', ''),
  'is kept on the order as typed, with no contact id');
select is(pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 2, null)) || '|' ||
          (pg_temp.contact(current_setting('o.a')::uuid, 1) ->> 'name'), 'ok|Marc Dubois',
  'a save sending no header keeps the contact');

-- ── what the key holds ──
select is(pg_temp.refusal(pg_temp.save('oc.a', current_setting('o.a')::uuid, 3, '{"contact": "Marc"}')),
  'DKQ06 contact', 'a contact is an object');
select is(pg_temp.refusal(pg_temp.save('oc.a', current_setting('o.a')::uuid, 3, '{"contact": {"email": "a@b.test"}}')),
  'DKQ06 contact', 'a contact has a name');
select is(pg_temp.refusal(pg_temp.save('oc.a', current_setting('o.a')::uuid, 3,
  '{"contact": {"name": "Marc", "role": "boss"}}')), 'DKQ06 contact', 'a contact holds no other key');
select is(pg_temp.refusal(pg_temp.save('oc.a', current_setting('o.a')::uuid, 3,
  '{"contact": {"name": "Marc", "email": "not an address"}}')), 'DKQ06 contact', 'its e-mail is an address');
select is(pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 3, '{"contact": null}')) || '|' ||
          coalesce(pg_temp.contact(current_setting('o.a')::uuid, 1)::text, '(none)'), 'ok|(none)',
  'a contact sent as null takes it away');

-- ── CT-4 and CT-1: frozen at confirmation; the contact edited, retired or erased moves no confirmed order ──
select is(pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 4, jsonb_build_object('contact',
  jsonb_build_object('contact_id', current_setting('c.a'), 'name', 'Ines Garnier')))) || '|' ||
  pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 5)::text',
    pg_temp.u(101), current_setting('o.a')))), 'ok|ok', 'fixture: the order naming Ines Garnier is confirmed');
select is((select frozen #>> '{header,contact,email}' from public.customer_order_revisions
            where order_id = current_setting('o.a')::uuid and revision = 1), 'ines@lumi.test',
  'the confirmation freezes the contact with the header');
select is(pg_temp.code(pg_temp.save_contact(504, jsonb_build_object('id', current_setting('c.a'),
  'name', 'Ines Garnier-Roche', 'email', 'ines.roche@lumi.test'))) || '|' ||
  pg_temp.code(pg_temp.run_as(1, format('select public.customer_contact_retire_v1(%L, %L, %L, true)::text',
    pg_temp.u(101), pg_temp.u(505), current_setting('c.a')))), 'ok|ok', 'fixture: the contact is renamed, then retired');
select is(pg_temp.read(current_setting('o.a')::uuid) #>> '{revisions,0,header,contact}',
  jsonb_build_object('contact_id', current_setting('c.a'), 'name', 'Ines Garnier', 'email', 'ines@lumi.test',
                     'phone', '+33 4 67 00 00 01')::text,
  'the confirmed order still names the contact as it was, though it was edited and retired since');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.a')))) || '|' || (pg_temp.contact(current_setting('o.a')::uuid, 2) ->> 'email'),
  'ok|ines@lumi.test', 'an amendment carries the copy of the revision it copies');
select is(pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 1, jsonb_build_object('contact',
  jsonb_build_object('contact_id', current_setting('c.a'), 'name', 'Ines Garnier')))) || '|' ||
  (pg_temp.contact(current_setting('o.a')::uuid, 2) ->> 'email'), 'ok|ines.roche@lumi.test',
  'the amended draft naming the retired contact again copies it as it is now');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.customer_contact_erase_v1(%L, %L, %L)::text',
  pg_temp.u(101), pg_temp.u(506), current_setting('c.a2')))) || '|' ||
  pg_temp.code(pg_temp.save('oc.a', current_setting('o.a')::uuid, 2, jsonb_build_object('contact',
  jsonb_build_object('contact_id', current_setting('c.a2'), 'name', 'Paul Roux')))) || '|' ||
  coalesce(pg_temp.contact(current_setting('o.a')::uuid, 2) ->> 'contact_id', '(none)') || '|' ||
  (pg_temp.contact(current_setting('o.a')::uuid, 2) ->> 'name'), 'ok|ok|(none)|Paul Roux',
  'a contact erased since it was read is kept as typed, without its id');

-- ── sales orders off: no suggestion ──
update public.workspaces set feature_flags = feature_flags || '{"salesOrders": false}' where id = pg_temp.u(101);
select is(pg_temp.code(pg_temp.run_as(1, format('select public.order_contact_suggestions_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('oc.a')))), 'DKQ10', 'with sales orders off nobody is suggested');

select * from finish();
rollback;
