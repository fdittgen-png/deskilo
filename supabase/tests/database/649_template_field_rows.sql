-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4396 (1046): the template field registry is rows. template_field_registry() answers the rows of
-- template_field_entries, each one's record, in id order (C collation) -- the answer the configuration transfer and the
-- inspection read, whose md5 is the registry revision. A row keeps its record without the id, which the reader puts back. The reader and the walker over
-- it are stable, not immutable (they read a table). A signed-in role reads the rows; a delegated assistant session reads
-- none, and nobody but a migration writes them. Rolled back.
begin;
select plan(9);

select is(md5(public.template_field_registry()::text),
          md5(coalesce((select jsonb_agg(e.entry || jsonb_build_object('id', e.field_id) order by e.field_id collate "C")
                         from public.template_field_entries e), '[]'::jsonb)::text),
          'the registry is its rows, each record with its id, in id order');
select is(jsonb_array_length(public.template_field_registry()), (select count(*)::int from public.template_field_entries),
          'one record per row');
select ok((select count(*) from public.template_field_entries) > 400, 'the rows hold the whole registry (470 fields at 1046)');
select is((select count(*)::int from jsonb_array_elements(public.template_field_registry()) r
             where not exists (select 1 from public.template_field_entries e where e.field_id = r ->> 'id')), 0,
          'each record answers the id of its row');
select is((select array_agg(r ->> 'id' order by o) from jsonb_array_elements(public.template_field_registry()) with ordinality x (r, o)),
          (select array_agg(field_id order by field_id collate "C") from public.template_field_entries),
          'the records come in id order, C collation');
select is((select string_agg(proname || ':' || provolatile::text, ' ' order by proname) from pg_proc p
             join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and proname in ('template_field_registry', 'template_walk_payload')),
          'template_field_registry:s template_walk_payload:s', 'the reader and the walker over it are stable');

-- a signed-in member reads the registry; an assistant session acting for one reads none; nobody writes
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000043960001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'rows4396@deskilo.test', '', now(), now(), now());
select set_config('request.jwt.claims', '{"sub": "00000000-0000-4000-8000-000043960001", "role": "authenticated"}', true);
set local role authenticated;
select ok(jsonb_array_length(public.template_field_registry()) > 400, 'a signed-in role reads the whole registry');
select throws_ok($$insert into public.template_field_entries (field_id, entry) values ('x', '{"id": "x"}')$$, '42501', null,
                 'and cannot write a row');
reset role;
select set_config('request.jwt.claims', '{"sub": "00000000-0000-4000-8000-000043960001", "role": "authenticated", "client_id": "assistant-4396"}', true);
set local role authenticated;
select is(public.template_field_registry(), '[]'::jsonb, 'an assistant session acting for a member reads an empty registry');
reset role;

select * from finish();
rollback;
