-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The groups a business sorts its billing customers into (1283): customer_groups, written and read only by its functions,
-- and the group of each customer. A code is unique in its business whatever its case; a group is edited and archived at
-- the revision it was read; only a customer of the business has a group, one of the same business; an archived group
-- stays on its customers and is given to no other. Another business reads and writes nothing of them. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00507500' || lpad(n::text, 4, '0'))::uuid;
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
       'custgroup' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner of business 101; 2 a coworker there without any right; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Customer groups', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}'),
       (pg_temp.u(102), 'Another business', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

-- saves the group p_g of business p_ws as user n, under request p_req
create function pg_temp.save(n int, p_ws uuid, p_req int, p_g jsonb, p_claims jsonb default '{}'::jsonb)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_group_v1(%L, %L, %L::jsonb)::text',
    p_ws, pg_temp.u(p_req), p_g), p_claims)
$$;
create function pg_temp.archive(n int, p_ws uuid, p_req int, p_id text, p_archived boolean, p_revision int)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.archive_customer_group_v1(%L, %L, %L, %L, %L)::text',
    p_ws, pg_temp.u(p_req), p_id, p_archived, p_revision))
$$;
create function pg_temp.give(n int, p_ws uuid, p_subject text, p_group text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.set_customer_group_v1(%L, %L, %L)::text', p_ws, p_subject, p_group))
$$;
create function pg_temp.list(n int, p_ws uuid) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_groups_v1(%L)::text', p_ws))
$$;
-- the group a customer's row of billing_customers_v1 names; 'missing' when the row has no such key
create function pg_temp.group_on_row(p_subject text) returns jsonb language sql as $$
  select coalesce(r -> 'group', '"missing"'::jsonb)
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.billing_customers_v1(%L)::text', pg_temp.u(101)))::jsonb) r
   where r ->> 'subject_id' = p_subject
$$;
create function pg_temp.customer(n int, p_ws uuid, p_company text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.billing_customer_create_v1(%L, %L::jsonb)::text',
    p_ws, jsonb_build_object('company', p_company)))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('cg.a', pg_temp.customer(1, pg_temp.u(101), 'Atelier Lumi'), false);
  perform set_config('cg.b', pg_temp.customer(1, pg_temp.u(101), 'Brume SARL'), false);
  perform set_config('cg.other', pg_temp.customer(4, pg_temp.u(102), 'Elsewhere SARL'), false);
  perform set_config('g.one', pg_temp.save(1, pg_temp.u(101), 501, '{"code": " Resale ", "name": " Resellers "}'), false);
  perform set_config('g.id', current_setting('g.one')::jsonb ->> 'id', false);
end $setup$;

-- ── saving ──
select is(current_setting('g.one')::jsonb - 'id',
  '{"code": "Resale", "name": "Resellers", "archived": false, "revision": 1}'::jsonb,
  'a new group is answered as it is stored, without the spaces around its code and its name');
select is(pg_temp.save(1, pg_temp.u(101), 501, '{"code": " Resale ", "name": " Resellers "}')::jsonb,
  current_setting('g.one')::jsonb || '{"replayed": true}'::jsonb, 'the same request again answers the same group');
select is((select count(*)::int from public.customer_groups where workspace_id = pg_temp.u(101)), 1,
  'and makes no second one');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 502, '{"code": "RESALE", "name": "Others"}')), 'DKU11',
  'a second code in another case is refused');
select set_config('g.elsewhere', pg_temp.save(4, pg_temp.u(102), 503, '{"code": "resale", "name": "Resellers"}')::jsonb ->> 'id', false);
select isnt(current_setting('g.elsewhere'), '', 'another business takes the same code');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 504, '{"code": "  ", "name": "No code"}')), 'DKU10 code',
  'a group needs a code');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 505, jsonb_build_object('code', repeat('x', 21), 'name', 'Long'))),
  'DKU10 code', 'of at most 20 characters');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 506, '{"code": "N", "name": " "}')), 'DKU10 name',
  'a group needs a name');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 507, jsonb_build_object('code', 'N', 'name', repeat('x', 81)))),
  'DKU10 name', 'of at most 80 characters');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 508,
  jsonb_build_object('code', repeat('x', 20), 'name', repeat('y', 80)))), 'ok', 'the longest code and name are taken');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 509, '["Resale"]')), 'DKU10 group',
  'a group is an object of named fields');
select is(pg_temp.save(1, pg_temp.u(101), 510, jsonb_build_object('id', current_setting('g.id'), 'code', 'RESALE',
  'name', 'Shops', 'revision', 1))::jsonb - 'id',
  '{"code": "RESALE", "name": "Shops", "archived": false, "revision": 2}'::jsonb,
  'a group is renamed, and its own code may change its case');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 511, jsonb_build_object('id', current_setting('g.id'),
  'code', 'RESALE', 'name', 'Late', 'revision', 1))), 'DKU05 2', 'an edit of a revision that has moved is refused');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 512, jsonb_build_object('id', current_setting('g.id'),
  'code', repeat('X', 20), 'name', 'Shops', 'revision', 2))), 'DKU11', 'and so is the code of another group');
select is(pg_temp.refusal(pg_temp.save(1, pg_temp.u(101), 513, jsonb_build_object('id', current_setting('g.elsewhere'),
  'code', 'E', 'name', 'E', 'revision', 1))), 'DKU12', 'a group of another business is unknown here');

-- ── a customer in a group ──
select is(pg_temp.group_on_row(current_setting('cg.a')), 'null'::jsonb, 'a customer in no group says so on its row');
select is(pg_temp.give(1, pg_temp.u(101), current_setting('cg.a'), current_setting('g.id'))::jsonb #>> '{group,code}',
  'RESALE', 'a customer is put in a group');
select is(pg_temp.group_on_row(current_setting('cg.a')) - 'id',
  '{"code": "RESALE", "name": "Shops", "archived": false, "revision": 2}'::jsonb, 'and its row names the group');
select is(pg_temp.refusal(pg_temp.give(1, pg_temp.u(101), pg_temp.u(202)::text, current_setting('g.id'))), 'DKU04',
  'a member who is no customer has no group');
select is(pg_temp.refusal(pg_temp.give(1, pg_temp.u(101), current_setting('cg.other'), current_setting('g.id'))), 'DKU04',
  'nor has a customer of another business');
select is(pg_temp.refusal(pg_temp.give(1, pg_temp.u(101), current_setting('cg.b'), current_setting('g.elsewhere'))), 'DKU12',
  'a group of another business is refused');
select throws_ok(format('update public.members set customer_group_id = %L where id = %L',
  current_setting('g.elsewhere'), current_setting('cg.b')), '23503', null, 'and the table itself refuses it');
select is((select customer_group_id from public.members where id = pg_temp.u(202)), null, 'the member still has none');

-- ── archiving ──
select is(pg_temp.refusal(pg_temp.archive(1, pg_temp.u(101), 520, current_setting('g.id'), true, 1)), 'DKU05 2',
  'an archive of a revision that has moved is refused');
select is(pg_temp.refusal(pg_temp.archive(1, pg_temp.u(101), 521, current_setting('g.elsewhere'), true, 1)), 'DKU12',
  'and so is one of a group of another business');
select is(pg_temp.archive(1, pg_temp.u(101), 522, current_setting('g.id'), true, 2)::jsonb - 'id',
  '{"code": "RESALE", "name": "Shops", "archived": true, "revision": 3}'::jsonb, 'a group is archived');
select is(pg_temp.archive(1, pg_temp.u(101), 522, current_setting('g.id'), true, 2)::jsonb ->> 'replayed', 'true',
  'the same request again answers the same');
select is(pg_temp.group_on_row(current_setting('cg.a')) ->> 'archived', 'true', 'it stays on its customer');
select is(pg_temp.refusal(pg_temp.give(1, pg_temp.u(101), current_setting('cg.b'), current_setting('g.id'))), 'DKU13',
  'and is given to no other');
select is(pg_temp.code(pg_temp.give(1, pg_temp.u(101), current_setting('cg.a'), current_setting('g.id'))), 'ok',
  'the customer that has it may be saved with it');
select is(pg_temp.give(1, pg_temp.u(101), current_setting('cg.a'), null)::jsonb -> 'group', 'null'::jsonb,
  'a customer leaves its group');
select is(pg_temp.refusal(pg_temp.give(1, pg_temp.u(101), current_setting('cg.a'), current_setting('g.id'))), 'DKU13',
  'and is not put back in it while it is archived');
select is(pg_temp.archive(1, pg_temp.u(101), 523, current_setting('g.id'), false, 3)::jsonb ->> 'archived', 'false',
  'a group is taken back');
select is(pg_temp.code(pg_temp.give(1, pg_temp.u(101), current_setting('cg.a'), current_setting('g.id'))), 'ok',
  'and given again');

-- ── who may ──
select is(pg_temp.code(pg_temp.save(2, pg_temp.u(101), 530, '{"code": "C", "name": "C"}')) || '|'
  || pg_temp.code(pg_temp.archive(2, pg_temp.u(101), 531, current_setting('g.id'), true, 4)) || '|'
  || pg_temp.code(pg_temp.give(2, pg_temp.u(101), current_setting('cg.b'), current_setting('g.id'))) || '|'
  || pg_temp.code(pg_temp.list(2, pg_temp.u(101))), 'DKN01|DKN01|DKN01|DKN01',
  'whoever may not manage the customers writes no group and reads none');
select is(pg_temp.code(pg_temp.save(1, pg_temp.u(101), 532, '{"code": "C", "name": "C"}', '{"client_id": "assistant"}')),
  'DKU02', 'an assistant session writes no group');
select is((select string_agg(r ->> 'name', ',' order by n)
             from jsonb_array_elements(pg_temp.list(1, pg_temp.u(101))::jsonb) with ordinality x(r, n)),
  'Shops,' || repeat('y', 80), 'whoever reads the customers reads the groups of the business by name');

-- ── another business, and the table itself ──
select is(pg_temp.code(pg_temp.list(4, pg_temp.u(101))) || '|'
  || pg_temp.code(pg_temp.save(4, pg_temp.u(101), 540, '{"code": "P", "name": "Planted"}')) || '|'
  || pg_temp.code(pg_temp.archive(4, pg_temp.u(101), 541, current_setting('g.id'), true, 4)) || '|'
  || pg_temp.code(pg_temp.give(4, pg_temp.u(101), current_setting('cg.a'), null)), 'DKN01|DKN01|DKN01|DKN01',
  'the owner of another business reads and writes no group of this one');
select is(pg_temp.run_as(1, 'select count(*)::text from public.customer_groups') || '|'
  || pg_temp.run_as(2, 'select count(*)::text from public.customer_groups') || '|'
  || pg_temp.run_as(4, 'select count(*)::text from public.customer_groups'), '0|0|0',
  'a direct read of the table gives no row, not even to the owner');
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$insert into public.customer_groups (workspace_id, code, name) values (%L, 'D', 'Direct') returning id::text$s$,
  pg_temp.u(101)))), '42501', 'nor is it written directly');
select is(pg_temp.code(pg_temp.run_as(1, format(
  $s$update public.members set customer_group_id = null where id = %L returning id::text$s$, current_setting('cg.a')))),
  'DKN01', 'nor is the group of a customer: it changes through its command');

-- ── a customer that stops being one, and the export ──
select set_config('deskilo.customer_handover', 'on', true);
select lives_ok(format('update public.members set status = ''exited'' where id = %L', current_setting('cg.a')),
  'the handover of a customer in a group is not refused for the group');
select set_config('deskilo.customer_handover', '', true);
select isnt((select customer_group_id from public.members where id = current_setting('cg.a')::uuid), null, 'and keeps its group with the billing record that stays');
select ok((public.house_member_return_columns() -> 'reset') ? 'customer_group_id', 'a returning member starts without one');
select ok(exists (select 1 from public.export_tables where table_name = 'customer_groups'),
  'the groups are in the export of the business');

select * from finish();
rollback;
