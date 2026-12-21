-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The persons a business knows at one of its billing customers (1249): customer_contacts, written only by its commands.
-- A contact is saved, one of a customer's contacts is its preferred one, a contact is retired (kept, no longer offered)
-- or erased (its data gone). Who may: the manager of the billing customers, in the app, while sales orders are on; who
-- reads: whoever reads the billing customers. Another business reads and writes nothing of them. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508900' || lpad(n::text, 4, '0'))::uuid;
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'custcontact' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner of business 101; 2 a coworker there without any right; 4 the owner of business 102, which has sales orders off
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Customer contacts 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'No orders 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- saves the contact p_c of business p_ws as user n, under request p_req
create function pg_temp.save(n int, p_ws uuid, p_req int, p_c jsonb, p_claims jsonb default '{}'::jsonb)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_contact_save_v1(%L, %L, %L::jsonb)::text',
    p_ws, pg_temp.u(p_req), p_c), p_claims)
$$;
create function pg_temp.list(n int, p_subject text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_contacts_v1(%L, %L)::text', pg_temp.u(101), p_subject))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('cc.a', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
end $setup$;

-- ── saving ──
select set_config('c.one', pg_temp.save(1, pg_temp.u(101), 501, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', ' Ines Garnier ', 'function', 'Buyer', 'email', 'ines@lumi.test', 'phone', '+33 4 67 00 00 01',
  'note', 'Mornings only', 'preferred', true))::jsonb ->> 'id', false);
select isnt(current_setting('c.one'), null, 'a contact of a customer is saved');
select is((select name || '|' || function || '|' || email || '|' || phone || '|' || note || '|' || preferred::text
             || '|' || revision from public.customer_contacts where id = current_setting('c.one')::uuid),
  'Ines Garnier|Buyer|ines@lumi.test|+33 4 67 00 00 01|Mornings only|true|1',
  'with its name trimmed, its function, e-mail, phone, note, preferred and its first revision');
select set_config('c.two', pg_temp.save(1, pg_temp.u(101), 502, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Paul Roux', 'email', 'paul@lumi.test'))::jsonb ->> 'id', false);
select is((select count(*)::int from public.customer_contacts where member_id = current_setting('cc.a')::uuid), 2,
  'a second contact of the same customer');
select is(pg_temp.save(1, pg_temp.u(101), 502, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Paul Roux', 'email', 'paul@lumi.test'))::jsonb ->> 'id', current_setting('c.two'),
  'the same request sent again answers the contact it made');
select is((select count(*)::int from public.customer_contacts where member_id = current_setting('cc.a')::uuid), 2,
  'and makes no second one');
select is((pg_temp.list(1, current_setting('cc.a'))::jsonb -> 0 ->> 'id'), current_setting('c.one'),
  'the list names the preferred contact first');

-- ── one preferred contact per customer; a change at the revision read ──
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 503, jsonb_build_object('id', current_setting('c.two'),
  'revision', 1, 'preferred', true))), 'ok', 'making the second contact preferred');
select is((select string_agg(name, ',' order by name) from public.customer_contacts
            where member_id = current_setting('cc.a')::uuid and preferred), 'Paul Roux',
  'frees the first: a customer has one preferred contact');
select is((select email || '|' || revision from public.customer_contacts where id = current_setting('c.two')::uuid),
  'paul@lumi.test|2', 'a field not sent keeps its value, and the revision moves');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 504, jsonb_build_object('id', current_setting('c.two'),
  'revision', 1, 'name', 'Paul R.'))), 'DKQ02', 'a change at a revision no longer current is refused');

-- ── what a contact holds ──
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 505, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', '  '))), 'DKQ06 name', 'a contact has a name');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 506, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Lea', 'email', 'not an address'))), 'DKQ06 email', 'an e-mail is an address');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 507, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Lea', 'function', repeat('x', 61)))), 'DKQ06 function', 'a function is at most 60 characters');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 508, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Lea', 'note', repeat('x', 201)))), 'DKQ06 note', 'a note is at most 200 characters');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 509, jsonb_build_object('subject_id', pg_temp.u(201),
  'name', 'Lea'))), 'ok', 'a member billed as a customer may have contacts too');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 510, jsonb_build_object('subject_id', pg_temp.u(999),
  'name', 'Lea'))), 'DKU04', 'a subject that is no customer of the business is refused');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 511, jsonb_build_object('id', pg_temp.u(998),
  'name', 'Lea'))), 'DKQ06 contact_id', 'an unknown contact is refused');

-- ── retired: kept and listed, no longer preferred ──
select is(pg_temp.run_as(1, format('select public.customer_contact_retire_v1(%L, %L, %L, true)::text',
  pg_temp.u(101), pg_temp.u(512), current_setting('c.two')))::jsonb ->> 'retired', 'true', 'a contact is retired');
select is((select preferred::text || '|' || (retired_at is not null)::text from public.customer_contacts
            where id = current_setting('c.two')::uuid), 'false|true', 'a retired contact is no longer the preferred one');
select is(jsonb_array_length(pg_temp.list(1, current_setting('cc.a'))::jsonb), 2,
  'the customer''s list still holds it, said retired');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 513, jsonb_build_object('id', current_setting('c.two'),
  'preferred', true))), 'DKQ06 preferred', 'a retired contact is not made preferred');

-- ── erased: the person's data is gone ──
select is(pg_temp.run_as(1, format('select public.customer_contact_erase_v1(%L, %L, %L)::text',
  pg_temp.u(101), pg_temp.u(514), current_setting('c.two')))::jsonb ->> 'erased', 'true', 'a contact is erased');
select is((select count(*)::int from public.customer_contacts where id = current_setting('c.two')::uuid), 0,
  'its row is gone');

-- ── who may ──
select is(pg_temp.code(pg_temp.save(2, pg_temp.u(101), 515, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Lea'))), 'DKN01', 'a coworker without the right to manage the customers writes no contact');
select is(pg_temp.code(pg_temp.list(2, current_setting('cc.a'))), 'DKN01', 'nor reads them');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 516, jsonb_build_object('subject_id', current_setting('cc.a'),
  'name', 'Lea'), '{"client_id": "assistant"}')), 'DKU02', 'an assistant session writes no contact');
select is(pg_temp.code(pg_temp.save(4, pg_temp.u(102), 517, jsonb_build_object('subject_id', pg_temp.u(204),
  'name', 'Lea'))), 'DKQ10', 'no contact is written while sales orders are off');
select is(pg_temp.run_as(1, 'select count(*)::text from public.customer_contacts'), '2',
  'the issuer reads the two contacts the business keeps');

-- ── another business reads and writes nothing ──
select is(pg_temp.run_as(4, 'select count(*)::text from public.customer_contacts'), '0',
  'the owner of another business reads no contact of this one');
select is(pg_temp.code(pg_temp.save(4, pg_temp.u(101), 518, jsonb_build_object('id', current_setting('c.one'),
  'name', 'Taken'))) || '|' || pg_temp.code(pg_temp.run_as(4, format(
  $s$insert into public.customer_contacts (workspace_id, member_id, name) values (%L, %L, 'Planted') returning id::text$s$,
  pg_temp.u(101), current_setting('cc.a')))), 'DKN01|42501',
  'nor changes one through the command or writes one into the table');

select * from finish();
rollback;
