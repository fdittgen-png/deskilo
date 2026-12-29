-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Whom an order of a customer may name as its contact (1250): order_contact_suggestions_v1 answers the customer's
-- contacts that are not retired, the preferred one first; then, only when the customer is linked to another business
-- by a confirmed link, the persons that business's published card shows, with nothing but the name the card publishes.
-- The card is what anyone already reads (public_workspace_cards); the business's member list is never read. Asked by
-- the issuer, in the app, while sales orders are on. Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508910' || lpad(n::text, 4, '0'))::uuid;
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'ordersuggest' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner and issuer of the seller 101; 2 a coworker there without any right; 4 the owner of 102, the business one
-- customer is; 103 is the business of another customer
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Suggestions 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas'),
       (pg_temp.u(102), 'Studio Nord 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}',
        'vat_registered', 'FR40303265045', '30326504500014', '1 quai Nord', 'Sète', '34200', '1 quai Nord, 34200 Sète'),
       (pg_temp.u(103), 'Atelier Sud 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), '{}',
        'vat_registered', 'FR40303265045', '30326504500014', '2 quai Sud', 'Sète', '34200', '2 quai Sud, 34200 Sète');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01'),
       (pg_temp.u(205), pg_temp.u(103), pg_temp.u(4), true, true, 'active', '2026-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));

create function pg_temp.customer(p_name text) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, %L::jsonb, 'business')::text$s$, pg_temp.u(101),
    jsonb_build_object('company', p_name, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR')))
$$;
create function pg_temp.contact(p_req int, p_subject text, p_name text, p_preferred boolean) returns text
language sql as $$
  select pg_temp.run_as(1, format('select public.customer_contact_save_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('subject_id', p_subject, 'name', p_name,
      'email', lower(replace(p_name, ' ', '.')) || '@example.test', 'preferred', p_preferred)))::jsonb ->> 'id'
$$;
create function pg_temp.suggest(n int, p_subject text, p_claims jsonb default '{}'::jsonb) returns text
language sql as $$
  select pg_temp.run_as(n, format('select public.order_contact_suggestions_v1(%L, %L)::text', pg_temp.u(101), p_subject),
    p_claims)
$$;
-- the names suggested for p_subject, in their order, each with where it comes from
create function pg_temp.names(p_subject text) returns text language sql as $$
  select string_agg((e ->> 'source') || ':' || (e ->> 'name'), ',' order by o)
    from jsonb_array_elements(pg_temp.suggest(1, p_subject)::jsonb) with ordinality x(e, o)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('s.a', pg_temp.customer('Atelier Lumi'), false);
  perform set_config('s.b', pg_temp.customer('Maison Bleue'), false);
  perform set_config('s.c', pg_temp.customer('Forge Rouge'), false);
  perform set_config('s.d', pg_temp.customer('Ferme Verte'), false);
  -- customer a: three contacts, the second one preferred, the third retired
  perform pg_temp.contact(501, current_setting('s.a'), 'Zoe Martin', false);
  perform pg_temp.contact(502, current_setting('s.a'), 'Yann Petit', true);
  perform set_config('s.retired', pg_temp.contact(503, current_setting('s.a'), 'Anne Leroy', false), false);
  perform pg_temp.run_as(1, format('select public.customer_contact_retire_v1(%L, %L, %L, true)::text',
    pg_temp.u(101), pg_temp.u(504), current_setting('s.retired')));
  -- customer b: one contact of its own
  perform pg_temp.contact(505, current_setting('s.b'), 'Bruno Morel', false);
end $setup$;
-- a is business 102 (confirmed), b asked to be 103 (requested), c was 102 and the link was revoked
insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_at,
                                        decided_at, revoked_at)
values (pg_temp.u(101), current_setting('s.a')::uuid, pg_temp.u(102), 'confirmed', pg_temp.u(601),
        now() - interval '2 days', now() - interval '1 day', null),
       (pg_temp.u(101), current_setting('s.b')::uuid, pg_temp.u(103), 'requested', pg_temp.u(602),
        now() - interval '1 day', null, null),
       (pg_temp.u(101), current_setting('s.c')::uuid, pg_temp.u(102), 'revoked', pg_temp.u(603),
        now() - interval '3 days', now() - interval '2 days', now() - interval '1 day');
-- the cards of 102 and 103 as published: the persons each shows, and what else a card says
insert into public.public_workspace_cards (workspace_id, name, search_text, document)
values (pg_temp.u(102), 'Studio Nord', 'Studio Nord', jsonb_build_object('name', 'Studio Nord', 'address', '1 quai Nord',
          'contacts', jsonb_build_array(
            jsonb_build_object('user_id', pg_temp.u(4), 'name', 'Lena Berg', 'owner', true, 'available', true),
            jsonb_build_object('user_id', pg_temp.u(3), 'name', 'Omar Haddad', 'owner', false, 'available', false)))),
       (pg_temp.u(103), 'Atelier Sud', 'Atelier Sud', jsonb_build_object('name', 'Atelier Sud',
          'contacts', jsonb_build_array(jsonb_build_object('user_id', pg_temp.u(4), 'name', 'Lena Berg', 'owner', true))));

-- ── CT-2: the customer's own contacts, the preferred one first, none retired, none of another customer ──
select is(pg_temp.names(current_setting('s.b')), 'contact:Bruno Morel',
  'a customer with a requested link is suggested its own contacts only');
select alike(pg_temp.names(current_setting('s.a')), 'contact:Yann Petit,contact:Zoe Martin%',
  'the preferred contact comes first, then the others by name');
select unalike(pg_temp.names(current_setting('s.a')), '%Anne Leroy%', 'a retired contact is not suggested');
select unalike(pg_temp.names(current_setting('s.a')), '%Bruno Morel%', 'nor a contact of another customer');
select is((pg_temp.suggest(1, current_setting('s.a'))::jsonb -> 0) - 'contact_id',
  jsonb_build_object('source', 'contact', 'name', 'Yann Petit', 'function', '', 'email', 'yann.petit@example.test',
                     'phone', '', 'preferred', true),
  'a contact is suggested with what an order copies of it and how it is known');

-- ── CT-3: the published card of the business a confirmed link names follows the contacts ──
select is(pg_temp.names(current_setting('s.a')),
  'contact:Yann Petit,contact:Zoe Martin,card:Lena Berg,card:Omar Haddad',
  'a confirmed link adds the persons its business''s card shows, after the contacts, in the card''s order');
select is((select array_agg(distinct k order by k)
             from jsonb_array_elements(pg_temp.suggest(1, current_setting('s.a'))::jsonb) e,
                  jsonb_object_keys(e) k where e ->> 'source' = 'card'), array['name', 'source'],
  'a person of the card carries the name the card publishes and nothing else');
select is(pg_temp.names(current_setting('s.c')), null, 'a revoked link adds nothing');
select is(pg_temp.suggest(1, current_setting('s.d')), '[]', 'a customer with no contact and no link is suggested nobody');
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(102), 'moved_away');
select is(pg_temp.names(current_setting('s.a')), 'contact:Yann Petit,contact:Zoe Martin',
  'a business that has moved to another server adds nobody');
delete from public.businesses_at_rest where workspace_id = pg_temp.u(102);
select is(pg_temp.names(current_setting('s.a')),
  'contact:Yann Petit,contact:Zoe Martin,card:Lena Berg,card:Omar Haddad',
  'and adds them again when it is back');
delete from public.public_workspace_cards where workspace_id = pg_temp.u(102);
select is(pg_temp.names(current_setting('s.a')), 'contact:Yann Petit,contact:Zoe Martin',
  'a business whose card is withdrawn adds nobody');

-- ── who may ask ──
select is(pg_temp.code(pg_temp.suggest(2, current_setting('s.a'))), 'P0001',
  'a coworker who issues nothing asks nothing, refused as the other order commands refuse them');
select is(pg_temp.code(pg_temp.suggest(1, current_setting('s.a'), '{"client_id": "assistant"}')), 'DKQ07',
  'an assistant session asks nothing');
select is(pg_temp.code(pg_temp.suggest(4, current_setting('s.a'))), 'P0001',
  'the owner of another business asks nothing of this one');
select is(pg_temp.code(pg_temp.suggest(1, pg_temp.u(999)::text)), 'DKI01', 'a subject that is no customer is refused');

select * from finish();
rollback;
