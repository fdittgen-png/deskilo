-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The addresses a business keeps for a billing customer beside the one it is billed at: customer_addresses, written and
-- read only by its functions. One of them at most is the default for a delivery; an address is archived, never deleted;
-- a save carries the revision it read, and the same request answers the same. A country and a postal code are refused
-- as they are for the customer itself, whose own cleaning answers for every input what it answered before. Another
-- business reads and writes nothing of them, and they leave with the person and with the customer. Rolled back.
begin;
select plan(64);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00540400' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::jsonb || p_claims)::text, true);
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
-- what a step of the fixture answered; a refused step stops the file
create function pg_temp.must(p_answer text) returns text language plpgsql as $f$
begin
  if p_answer like 'ERR %' or p_answer = 'null' then
    raise exception 'a step of the fixture was refused: %', p_answer;
  end if;
  return p_answer;
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'custaddress' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner of business 101; 2 a coworker there without any right; 3 an admin there who only reads its money; 4 the owner
-- of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
values (pg_temp.u(101), 'Customer addresses', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}',
        '{"admin": ["viewFinances"], "member": ["makeReservations"]}'),
       (pg_temp.u(102), 'Another business', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}',
        '{"admin": ["viewFinances"], "member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- saves the address p_a of the customer p_subject of business p_ws as user n, under request p_req
create function pg_temp.save(n int, p_ws uuid, p_req int, p_subject text, p_a jsonb, p_claims jsonb default '{}'::jsonb)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text',
    p_ws, pg_temp.u(p_req), p_subject, p_a), p_claims)
$$;
create function pg_temp.archive(n int, p_ws uuid, p_req int, p_id text, p_archived boolean, p_revision int,
  p_claims jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.archive_customer_address_v1(%L, %L, %L, %L, %L)::text',
    p_ws, pg_temp.u(p_req), p_id, p_archived, p_revision), p_claims)
$$;
create function pg_temp.list(n int, p_ws uuid, p_subject text, p_claims jsonb default '{}'::jsonb) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_addresses_v1(%L, %L)::text', p_ws, p_subject), p_claims)
$$;
-- the labels of a customer's list in its order: * the default, (x) an archived one
create function pg_temp.labels(p_subject text) returns text language sql as $$
  select coalesce(string_agg(case when r ->> 'archived' = 'true' then '(' || (r ->> 'label') || ')' else r ->> 'label' end
                             || case when r ->> 'default_for_delivery' = 'true' then '*' else '' end, ',' order by n), 'none')
    from jsonb_array_elements(pg_temp.must(pg_temp.list(1, pg_temp.u(101), p_subject))::jsonb) with ordinality x(r, n)
$$;
create function pg_temp.customer(n int, p_ws uuid, p_company text) returns text language sql as $$
  select pg_temp.must(pg_temp.run_as(n, format('select public.billing_customer_create_v1(%L, %L::jsonb)::text',
    p_ws, jsonb_build_object('company', p_company))))
$$;
-- the customer's own save with the party p_party: what its address is refused with
create function pg_temp.party(p_subject text, p_party jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), p_subject, p_party))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('ca.a', pg_temp.customer(1, pg_temp.u(101), 'Atelier Lumi'), false);
  perform set_config('ca.b', pg_temp.customer(1, pg_temp.u(101), 'Brume SARL'), false);
  perform set_config('ca.other', pg_temp.customer(4, pg_temp.u(102), 'Elsewhere SARL'), false);
  perform set_config('ad.one', pg_temp.must(pg_temp.save(1, pg_temp.u(101), 501, current_setting('ca.a'),
    '{"label": " Warehouse ", "recipient": " Goods in ", "street": " 8 quai des Tilleuls ", "postal_code": " 34120 ",
      "city": " Pezenas ", "country_code": " fr ", "phone": " 0400000000 ", "note": " Ring twice ",
      "default_for_delivery": true}')), false);
  perform set_config('ad.id', current_setting('ad.one')::jsonb ->> 'id', false);
  perform set_config('ad.elsewhere', pg_temp.must(pg_temp.save(4, pg_temp.u(102), 502, current_setting('ca.other'),
    '{"label": "Depot", "city": "Sete"}'))::jsonb ->> 'id', false);
end $setup$;

-- ── the customer's own cleaning is what it was ──
create function pg_temp.clean_before(p_party jsonb) returns jsonb language sql immutable as $$
  select coalesce(jsonb_object_agg(k, btrim(p_party ->> k)), '{}'::jsonb)
    from unnest(array['courtesy','first_name','last_name','company','street','postal_code',
                      'city','subdivision','country_code','vat_id','legal_id','email','phone']) k
   where p_party ? k and jsonb_typeof(p_party -> k) = 'string';
$$;
create temp table parties (n int, party jsonb);
insert into parties values
  (1, null), (2, 'null'), (3, '{}'), (4, '[]'), (5, '["street", "company"]'), (6, '"street"'), (7, '12'), (8, 'true'),
  (9, '{"courtesy": " Dr. ", "first_name": " Ada ", "last_name": "Byron ", "company": " Lumi", "street": " 1 rue du Port ",
        "postal_code": " 34120", "city": "Pezenas ", "subdivision": " 34 ", "country_code": " fr ", "vat_id": " FR1 ",
        "legal_id": " 2 ", "email": " a@example.test ", "phone": " 04 "}'),
  (10, '{"street": 12, "postal_code": 34120, "city": null, "country_code": ["FR"], "subdivision": {"a": 1}, "phone": true}'),
  (11, '{"street": "", "city": "   ", "label": "kept out", "note": "kept out", "country": "FR", "company": ""}'),
  (12, jsonb_build_object('street', E'\t1 rue\n', 'postal_code', repeat('9', 60), 'country_code', 'Nowhere'));
select is((select count(*)::int from parties
            where public.billing_party_clean(party) is distinct from pg_temp.clean_before(party)), 0,
  'the party of a customer is cleaned as before, for every input');
select is(public.postal_address_clean('{"street": " 1 rue ", "postal_code": 34120, "city": "Sete ", "phone": "04", "company": "L"}'),
  '{"street": "1 rue", "city": "Sete"}'::jsonb, 'an address is cleaned to its own named fields, as trimmed text');
select is(public.postal_address_clean(null), '{}'::jsonb, 'and nothing is an address without any');

-- ── saving ──
select is(current_setting('ad.one')::jsonb - 'id' - 'subject_id',
  '{"label": "Warehouse", "recipient": "Goods in", "street": "8 quai des Tilleuls", "postal_code": "34120", "city": "Pezenas",
    "subdivision": "", "country_code": "FR", "phone": "0400000000", "note": "Ring twice", "default_for_delivery": true,
    "archived": false, "revision": 1}'::jsonb, 'an address is answered as it is stored, trimmed, its country upper-case');
select is(current_setting('ad.one')::jsonb ->> 'subject_id', current_setting('ca.a'), 'and names its customer');
select is(pg_temp.save(1, pg_temp.u(101), 501, current_setting('ca.a'),
    '{"label": " Warehouse ", "recipient": " Goods in ", "street": " 8 quai des Tilleuls ", "postal_code": " 34120 ",
      "city": " Pezenas ", "country_code": " fr ", "phone": " 0400000000 ", "note": " Ring twice ",
      "default_for_delivery": true}')::jsonb,
  current_setting('ad.one')::jsonb || '{"replayed": true}'::jsonb, 'the same request again gives the first answer');
select is((select count(*)::int from public.customer_addresses where workspace_id = pg_temp.u(101)), 1, 'and makes no second one');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 501, current_setting('ca.a'), '{"label": "Other", "city": "Sete"}')),
  'DKG07', 'the request id of one address makes no other');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 501, current_setting('ca.b'),
    '{"label": " Warehouse ", "recipient": " Goods in ", "street": " 8 quai des Tilleuls ", "postal_code": " 34120 ",
      "city": " Pezenas ", "country_code": " fr ", "phone": " 0400000000 ", "note": " Ring twice ",
      "default_for_delivery": true}')), 'DKG07', 'nor the same one of another customer');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 503, current_setting('ca.a'), '{"label": "  ", "city": "Sete"}')),
  'DKU14 label', 'an address needs a label');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 504, current_setting('ca.a'),
  jsonb_build_object('label', repeat('x', 81), 'city', 'Sete'))), 'DKU14 label', 'of at most 80 characters');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 505, current_setting('ca.a'), '{"label": "Empty", "country_code": "FR"}')),
  'DKU14 street', 'and a street, a postal code or a city');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 506, current_setting('ca.a'),
  jsonb_build_object('label', 'L', 'city', 'Sete', 'recipient', repeat('x', 201)))), 'DKU14 recipient',
  'a recipient has at most 200 characters');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 507, current_setting('ca.a'),
  jsonb_build_object('label', 'L', 'city', 'Sete', 'phone', repeat('1', 61)))), 'DKU14 phone', 'a phone at most 60');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 508, current_setting('ca.a'),
  jsonb_build_object('label', 'L', 'city', 'Sete', 'note', repeat('x', 201)))), 'DKU14 note', 'and a note at most 200');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 509, current_setting('ca.a'), '["Warehouse"]')), 'DKU14 address',
  'an address is an object of named fields');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 510, current_setting('ca.a'),
  '{"label": "L", "city": "Sete", "default_for_delivery": "yes"}')), 'DKU14 default_for_delivery',
  'and its mark for deliveries is yes or no');

-- ── a wrong country and a wrong postal code, as for the customer itself ──
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 511, current_setting('ca.a'),
  '{"label": "L", "city": "Sete", "country_code": "QQ"}')),
  pg_temp.refusal(pg_temp.party(current_setting('ca.a'), '{"country_code": "QQ"}')),
  'a country no list holds is refused as for the customer, detail included');
select is(pg_temp.code(pg_temp.party(current_setting('ca.a'), '{"country_code": "QQ"}')), 'DKX08', 'which is a refusal');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 512, current_setting('ca.a'),
  '{"label": "L", "city": "Sete", "country_code": "France"}')),
  pg_temp.refusal(pg_temp.party(current_setting('ca.a'), '{"country_code": "France"}')), 'so is a country that is no code');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 513, current_setting('ca.a'),
  jsonb_build_object('label', 'L', 'postal_code', repeat('9', 41)))),
  pg_temp.code(pg_temp.party(current_setting('ca.a'), jsonb_build_object('postal_code', repeat('9', 41)))),
  'a postal code that is too long is refused as for the customer');
select is(pg_temp.code(pg_temp.party(current_setting('ca.a'), jsonb_build_object('postal_code', repeat('9', 41)))), '23514',
  'which is a refusal too');

-- ── one default ──
select set_config('ad.two', pg_temp.must(pg_temp.save(1, pg_temp.u(101), 520, current_setting('ca.a'),
  '{"label": "Atelier", "street": "2 rue Neuve", "city": "Sete", "default_for_delivery": true}'))::jsonb ->> 'id', false);
select is(pg_temp.labels(current_setting('ca.a')), 'Atelier*,Warehouse', 'a second default replaces the first');
select is((select revision from public.customer_addresses where id = current_setting('ad.id')::uuid), 2,
  'whose revision moves with it');
select throws_ok(format('update public.customer_addresses set default_for_delivery = true where id = %L', current_setting('ad.id')),
  '23505', null, 'and the table itself holds one default per customer');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 521, current_setting('ca.b'),
  '{"label": "Brume", "city": "Agde", "default_for_delivery": true}')), 'ok', 'another customer has its own');
select is(pg_temp.labels(current_setting('ca.a')), 'Atelier*,Warehouse', 'and changes nothing here');

-- ── editing ──
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 530, current_setting('ca.a'),
  jsonb_build_object('id', current_setting('ad.id'), 'label', 'Late', 'revision', 1))), 'DKU05 2',
  'an edit of a revision that has moved is refused');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 531, current_setting('ca.a'),
  jsonb_build_object('id', current_setting('ad.id'), 'label', 'Blind'))), 'DKU05 2', 'and so is one that names none');
select is(pg_temp.must(pg_temp.save(1, pg_temp.u(101), 532, current_setting('ca.a'),
  jsonb_build_object('id', current_setting('ad.id'), 'label', 'Store', 'phone', '', 'revision', 2)))::jsonb - 'id' - 'subject_id',
  '{"label": "Store", "recipient": "Goods in", "street": "8 quai des Tilleuls", "postal_code": "34120", "city": "Pezenas",
    "subdivision": "", "country_code": "FR", "phone": "", "note": "Ring twice", "default_for_delivery": false,
    "archived": false, "revision": 3}'::jsonb, 'an edit changes the fields it sends and keeps the others');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 533, current_setting('ca.b'),
  jsonb_build_object('id', current_setting('ad.id'), 'label', 'Moved', 'revision', 3))), 'DKU15',
  'an address of another customer is unknown');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 534, current_setting('ca.a'),
  jsonb_build_object('id', current_setting('ad.elsewhere'), 'label', 'Taken', 'revision', 1))), 'DKU15',
  'and so is one of another business');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 535, current_setting('ca.a'),
  '{"id": "nothing", "label": "None", "revision": 1}')), 'DKU15', 'or a text that is no id');

-- ── archiving ──
select is(pg_temp.refusal(pg_temp.archive(1, pg_temp.u(101), 540, current_setting('ad.two'), true, 9)), 'DKU05 1',
  'an archive of a revision that has moved is refused');
select is(pg_temp.refusal(pg_temp.archive(1, pg_temp.u(101), 541, current_setting('ad.elsewhere'), true, 1)), 'DKU15',
  'and so is one of an address of another business');
select is(pg_temp.must(pg_temp.archive(1, pg_temp.u(101), 542, current_setting('ad.two'), true, 1))::jsonb
  - array['id', 'subject_id', 'recipient', 'street', 'postal_code', 'city', 'subdivision', 'country_code', 'phone', 'note'],
  '{"label": "Atelier", "default_for_delivery": false, "archived": true, "revision": 2}'::jsonb, 'an address is archived');
select is(pg_temp.archive(1, pg_temp.u(101), 542, current_setting('ad.two'), true, 1)::jsonb ->> 'replayed', 'true',
  'the same request again answers the same');
select is(pg_temp.labels(current_setting('ca.a')), 'Store,(Atelier)', 'an archived default leaves no default');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 543, current_setting('ca.a'), jsonb_build_object(
  'id', current_setting('ad.two'), 'default_for_delivery', true, 'revision', 2))), 'DKU16', 'an archived address is no default');
select throws_ok(format('update public.customer_addresses set default_for_delivery = true where id = %L', current_setting('ad.two')),
  '23514', null, 'nor in the table itself');
select is(pg_temp.code(pg_temp.archive(1, pg_temp.u(101), 544, current_setting('ad.two'), false, 2)), 'ok', 'it is taken back');
select is(pg_temp.labels(current_setting('ca.a')), 'Atelier,Store', 'and is not the default again by itself');

-- ── the customer is a billing customer of the business ──
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 550, pg_temp.u(202)::text, '{"label": "Home", "city": "Sete"}')), 'DKU04',
  'a member who is no customer has no address');
select is(pg_temp.save(1, pg_temp.u(101), 551, pg_temp.u(299)::text, '{"label": "Home", "city": "Sete"}'),
  pg_temp.save(1, pg_temp.u(101), 552, pg_temp.u(202)::text, '{"label": "Home", "city": "Sete"}'),
  'and is answered as an unknown one');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 553, current_setting('ca.other'), '{"label": "Home", "city": "Sete"}')),
  'DKU04', 'so is a customer of another business');
select is(pg_temp.refusal(pg_temp.list(1, pg_temp.u(101), pg_temp.u(202)::text)) || '|'
  || pg_temp.refusal(pg_temp.list(1, pg_temp.u(101), pg_temp.u(299)::text)) || '|'
  || pg_temp.refusal(pg_temp.list(1, pg_temp.u(101), current_setting('ca.other'))), 'DKU04|DKU04|DKU04',
  'and their addresses are read as those of an unknown one');

-- ── who may ──
select is(pg_temp.code(pg_temp.list(3, pg_temp.u(101), current_setting('ca.a'))), 'ok', 'whoever reads the customers reads the addresses');
select is(pg_temp.code(pg_temp.save(3, pg_temp.u(101), 560, current_setting('ca.a'), '{"label": "R", "city": "Sete"}')) || '|'
  || pg_temp.code(pg_temp.archive(3, pg_temp.u(101), 561, current_setting('ad.id'), true, 3)), 'DKN01|DKN01',
  'and writes none without the right to manage them');
select is(pg_temp.code(pg_temp.save(2, pg_temp.u(101), 562, current_setting('ca.a'), '{"label": "C", "city": "Sete"}')) || '|'
  || pg_temp.code(pg_temp.archive(2, pg_temp.u(101), 563, current_setting('ad.id'), true, 3)) || '|'
  || pg_temp.code(pg_temp.list(2, pg_temp.u(101), current_setting('ca.a'))), 'DKN01|DKN01|DKN01',
  'a coworker without a right reads and writes none');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 564, current_setting('ca.a'), '{"label": "C", "city": "Sete"}', '{"client_id": "assistant"}'))
  || '|' || pg_temp.code(pg_temp.archive(1, pg_temp.u(101), 565, current_setting('ad.id'), true, 3, '{"client_id": "assistant"}'))
  || '|' || pg_temp.code(pg_temp.list(1, pg_temp.u(101), current_setting('ca.a'), '{"client_id": "assistant"}')), 'DKU02|DKU02|DKN01',
  'an assistant session reads and writes none');
select is(pg_temp.code(pg_temp.list(4, pg_temp.u(101), current_setting('ca.a'))) || '|'
  || pg_temp.code(pg_temp.save(4, pg_temp.u(101), 566, current_setting('ca.a'), '{"label": "P", "city": "Sete"}')) || '|'
  || pg_temp.code(pg_temp.archive(4, pg_temp.u(101), 567, current_setting('ad.id'), true, 3)), 'DKN01|DKN01|DKN01',
  'the owner of another business reads and writes no address of this one');
select is((select string_agg(pg_temp.run_as(n, 'select count(*)::text from public.customer_addresses'), '|' order by n)
             from generate_series(1, 4) n), '0|0|0|0', 'a direct read of the table gives no row, not even to the owner');
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$insert into public.customer_addresses (workspace_id, member_id, label, city) values (%L, %L, 'D', 'Sete') returning id::text$s$,
  pg_temp.u(101), current_setting('ca.a')))), '42501', 'nor is it written directly');
select throws_ok(format($s$insert into public.customer_addresses (workspace_id, member_id, label, city) values (%L, %L, 'X', 'Sete')$s$,
  pg_temp.u(101), current_setting('ca.other')), '23503', null, 'the table refuses a customer of another business');

-- ── the exports ──
select ok(exists (select 1 from public.export_tables where table_name = 'customer_addresses'),
  'the addresses are in the export of the business');
-- a customer that became a member keeps its rows: the member here stands for one
insert into public.customer_addresses (workspace_id, member_id, label, street, city)
values (pg_temp.u(101), pg_temp.u(202), 'Home', '3 rue Basse', 'Sete');
insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
values (pg_temp.u(101), pg_temp.u(570), 'customer_address_save', 'd',
        jsonb_build_object('subject_id', pg_temp.u(202), 'street', '3 rue Basse'));
select is(pg_temp.must(pg_temp.run_as(2, format('select (public.export_my_data(%L) -> ''customer_addresses'')::text', pg_temp.u(101))))::jsonb
  #>> '{0,street}', '3 rue Basse', 'and those of a person in their own');
select is(jsonb_array_length(pg_temp.must(pg_temp.run_as(2, format('select (public.export_my_data(%L) -> ''customer_addresses'')::text',
  pg_temp.u(101))))::jsonb), 1, 'which holds nobody else''s');

-- ── the erasures ──
select is(pg_temp.code(pg_temp.run_as(2, format('select public.erase_my_membership(%L)::text', pg_temp.u(101)))), 'ok',
  'a person erases their membership');
select is((select status from public.members where id = pg_temp.u(202)), 'exited', 'and has left');
select is((select count(*)::int from public.customer_addresses where member_id = pg_temp.u(202)), 0, 'their addresses are gone');
select is((select count(*)::int from public.purchase_requests where result ->> 'subject_id' = pg_temp.u(202)::text), 0,
  'and so are the answers that repeated them');
select isnt((select count(*)::int from public.customer_addresses where member_id = current_setting('ca.a')::uuid), 0,
  'those of a customer stay');
update public.members set one_time = true where id = current_setting('ca.b')::uuid;
select is(public.one_time_customer_release(pg_temp.u(101), current_setting('ca.b')::uuid), true,
  'an address keeps no customer met once that nothing else names');
select is((select count(*)::int from public.customer_addresses where member_id = current_setting('ca.b')::uuid)
  + (select count(*)::int from public.purchase_requests where result ->> 'subject_id' = current_setting('ca.b')), 0,
  'its addresses leave with it, and the answers that repeated them');

select * from finish();
rollback;
