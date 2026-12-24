-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who read a client's record, and the export handed to the client.
-- The list of reads is opened by one right, auditClientRecords, which nobody but the owner holds by default and which
-- opens nothing else; it is asked by client or by reader, newest first, in pages of fifty that lose and repeat no row
-- among equal times, and carries no content. The export is the record administrator's: the record, its notes with every
-- revision, the consents and the assignments of one client, with a reason, kept as an export and as a read, never with
-- its content. A repeat is built afresh for whoever may still have it, and is a read of its own.
-- And the text of a note stands in no invoice, money file, directory, public page, search, notice or event.
-- Rolled back.
begin;
select plan(123);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041830' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n, by an assistant when [p_assistant]: the statement's text, or the refusal's state, sentence and detail
create function pg_temp.run_as(n int, p_sql text, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')
    || case when p_assistant then jsonb_build_object('client_id', 'an-assistant') else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := btrim('ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(v_detail, ''));
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.closed() returns text language sql immutable as $$ select 'ERR DKN01 this page is closed to you' $$;
-- the list of reads of client [p_member] or by reader [p_reader], after [p_after]
create function pg_temp.reads_sql(p_member int, p_reader int, p_after jsonb default null, p_ws int default 101)
returns text language sql immutable as $f$
  select format('select public.client_record_reads_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_member),
                pg_temp.u(p_reader), p_after)
$f$;
create function pg_temp.export_sql(p_req int, p_member int, p_reason text, p_ws int default 101)
returns text language sql immutable as $f$
  select format('select public.client_record_export_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req),
                pg_temp.u(p_member), p_reason)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, who writes the records; 2 Ada, the record administrator; 3 Rhea, who holds the list of reads and nothing else; 4 Pia, a
-- practitioner Carla is assigned to; 5 Carla and 6 Dan, clients; 7 Sam, an administrator of the business with no right
-- on the records; 8 Lea, a record administrator who leaves; 9 Finn, who keeps the books; 10 a person outside;
-- 11 the owner of another business, 12 its client
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cr4183-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 12) n;
update public.profiles set display_name = 'Pia Example' where id = pg_temp.u(4);
update public.profiles set display_name = 'Lea Example' where id = pg_temp.u(8);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, city, postal_code,
                               vat_regime, vat_regime_confirmed_at, feature_flags) values
  (pg_temp.u(101), 'Practice Lifecycle', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 rue du Test', 'Pézenas', '34120',
   'not_subject', now(), '{"customRoles": true, "clientRecords": true, "services": true, "sessions": true, "moneyTab": true,
                           "invoicing": true, "accountingBook": true, "dataExport": true}'),
  (pg_temp.u(102), 'Other Practice', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(11), '2 rue du Test', 'Pézenas', '34120',
   'not_subject', now(), '{"clientRecords": true}');
-- the first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 7, 'active', case when n = 5 then 1 else 0 end, '2026-01-01'
  from generate_series(1, 9) n;
insert into public.members (id, workspace_id, user_id, is_owner, status, joined_at) values
  (pg_temp.u(211), pg_temp.u(102), pg_temp.u(11), true, 'active', '2026-01-01'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(12), false, 'active', '2026-01-01');
insert into public.workspace_roles (id, workspace_id, key, permissions, names, active, builtin) values
  (pg_temp.u(301), pg_temp.u(101), 'records', '{administerClientRecords}', '{"en": "Records"}', true, false),
  (pg_temp.u(302), pg_temp.u(101), 'audit', '{auditClientRecords}', '{"en": "Audit"}', true, false),
  (pg_temp.u(303), pg_temp.u(101), 'practice', '{readClientRecords,writeClientRecords}', '{"en": "Practice"}', true, false),
  (pg_temp.u(304), pg_temp.u(101), 'books', '{viewFinances,exportData,viewDirectory,manageReservations,viewPersonalData}',
   '{"en": "Books"}', true, false);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(301), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(301), pg_temp.u(208)),
  (pg_temp.u(101), pg_temp.u(302), pg_temp.u(203)), (pg_temp.u(101), pg_temp.u(303), pg_temp.u(204)),
  (pg_temp.u(101), pg_temp.u(304), pg_temp.u(209));

-- Carla's record, written by the owner, with a note in two revisions, a consent and an assignment; the marked texts are looked for later
do $d$ begin
  perform pg_temp.run_as(1, format('select public.client_record_create_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(901), pg_temp.u(205), 'Purposemark', 'operational'));
  update public.client_records set id = pg_temp.u(401) where member_id = pg_temp.u(205);
  perform pg_temp.run_as(1, format('select public.client_record_note_write_v1(%L, %L, %L, %L, 0, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(902), pg_temp.u(401), pg_temp.u(451), 'operational', 'Zqmarkednote first'));
  perform pg_temp.run_as(1, format('select public.client_record_note_write_v1(%L, %L, %L, %L, 1, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(903), pg_temp.u(401), pg_temp.u(451), 'operational', 'Zqmarkednote second'));
  perform pg_temp.run_as(2, format('select public.client_record_assign_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(904), pg_temp.u(205), pg_temp.u(204)));
  perform pg_temp.run_as(5, format('select public.client_consent_record_v1(%L, %L, %L, %L, %L, %L, 0, null)::text',
    pg_temp.u(101), pg_temp.u(905), pg_temp.u(205), 'Photos', 'v1', 'given'));
  perform pg_temp.run_as(4, format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(401)));
  perform pg_temp.run_as(8, format('select public.client_records_of_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(205)));
  update public.members set status = 'exited' where id = pg_temp.u(208);
end $d$;
select is((select count(*)::int from public.client_record_note_revisions where record_id = pg_temp.u(401))
          || ',' || (select count(*) from public.client_record_assignments where member_id = pg_temp.u(205))
          || ',' || (select count(*) from public.client_record_consents where member_id = pg_temp.u(205))
          || ',' || (select count(*) from public.client_record_reads where member_id = pg_temp.u(205)), '2,1,1,2',
          'Carla has two revisions of a note, an assignment, a consent, and two people read her record');

-- ── the right ───────────────────────────────────────────────────────────────────────────────────────────────────────
select ok('auditClientRecords' = any (public.role_permission_catalog()), 'the right to the list of reads is in the catalogue');
select ok(not 'auditClientRecords' = any (public.role_default_permissions('admin'))
          and not 'auditClientRecords' = any (public.role_default_permissions('member')),
          'neither an administrator nor a member holds it by default');
select is(jsonb_array_length(pg_temp.run_as(1, pg_temp.reads_sql(205, null))::jsonb -> 'items'), 2, 'the owner reads the list');
select is(jsonb_array_length(pg_temp.run_as(3, pg_temp.reads_sql(205, null))::jsonb -> 'items'), 2, 'and so does whoever holds the right');
select is(pg_temp.run_as(n, pg_temp.reads_sql(205, null)), pg_temp.closed(), 'the list is closed to ' || who)
  from (values (2, 'the record administrator alone'), (4, 'the practitioner who reads the record'), (5, 'the client herself'),
               (7, 'an administrator of the business'), (8, 'a record administrator who left'), (10, 'a person outside'),
               (11, 'the owner of another business')) t(n, who) order by n;
select is(pg_temp.run_as(3, pg_temp.reads_sql(205, null), true), pg_temp.closed(), 'an assistant acting for the holder is refused');
select is(pg_temp.run_as(1, pg_temp.reads_sql(205, null), true), pg_temp.closed(), 'and one acting for the owner');
select is(pg_temp.run_as(2, pg_temp.reads_sql(299, null)), pg_temp.closed(),
          'without the right a client who does not exist is refused in the same words');
select is(pg_temp.run_as(2, pg_temp.reads_sql(null, 299)), pg_temp.closed(), 'and a reader who does not exist');
select is(pg_temp.run_as(2, pg_temp.reads_sql(null, null)), pg_temp.closed(), 'and a question asked wrongly');
update public.workspaces set feature_flags = feature_flags || '{"clientRecords": false}' where id = pg_temp.u(101);
select is(pg_temp.run_as(3, pg_temp.reads_sql(205, null)), pg_temp.closed(), 'with the feature off the holder is refused in the same words');
select is(pg_temp.run_as(1, pg_temp.export_sql(920, 205, 'She asked')), pg_temp.closed(), 'and nobody exports');
update public.workspaces set feature_flags = feature_flags || '{"clientRecords": true}' where id = pg_temp.u(101);

-- the right opens the list and nothing else
select is(pg_temp.run_as(3, q), pg_temp.closed(), 'the right to the list opens ' || what)
  from (values
    (1, 'no record', format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(401))),
    (2, 'no list of records', format('select public.client_records_of_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(205))),
    (3, 'no consent', format('select public.client_consents_of_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(205))),
    (4, 'no note to write', format('select public.client_record_note_write_v1(%L, %L, %L, %L, 0, %L, %L)::text', pg_temp.u(101),
       pg_temp.u(921), pg_temp.u(401), pg_temp.u(452), 'operational', 'Mine')),
    (5, 'no export', pg_temp.export_sql(922, 205, 'She asked'))) t(n, what, q) order by n;
select is(pg_temp.run_as(n, 'select count(*)::text from public.' || t), 'ERR 42501 permission denied for table ' || t,
          t || ' is not read directly by person ' || n)
  from (values (1), (2), (3)) p(n), (values ('client_record_reads'), ('client_record_exports')) x(t) order by t, n;

-- ── the question ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(3, pg_temp.reads_sql(null, null)), 'ERR DKO01 the list is asked by client or by reader reads_question',
          'the list asks for a client or a reader');
select is(pg_temp.run_as(3, pg_temp.reads_sql(205, 204)), 'ERR DKO01 the list is asked by client or by reader reads_question',
          'and never for both');
select is(pg_temp.run_as(3, pg_temp.reads_sql(205, null, k)), 'ERR DKO01 the next page is asked by the key the last one gave page_key',
          'a key that is ' || what || ' is refused')
  from (values (1, 'a word', '"later"'::jsonb), (2, 'half a key', jsonb_build_object('id', pg_temp.u(1))),
               (3, 'no time', jsonb_build_object('id', pg_temp.u(1), 'read_at', 'soon')),
               (4, 'no id', '{"id": "one", "read_at": "2026-12-01T10:00:00Z"}'::jsonb),
               (5, 'empty', '{"id": null, "read_at": null}'::jsonb)) t(n, what, k) order by n;

-- ── what a row says ─────────────────────────────────────────────────────────────────────────────────────────────────
create temp table row_of_pia as
  select e from jsonb_array_elements(pg_temp.run_as(3, pg_temp.reads_sql(null, 204))::jsonb -> 'items') e;
select is((select e - 'id' - 'read_at' from row_of_pia),
          jsonb_build_object('member_id', pg_temp.u(205), 'reader_member_id', pg_temp.u(204), 'reader_name', 'Pia Example',
            'reach', 'assignment', 'read_kind', 'record', 'record_id', pg_temp.u(401), 'revision_ids',
            (select jsonb_agg(id) from public.client_record_note_revisions where record_id = pg_temp.u(401) and revision = 2)),
          'by reader: who, of whom, on what ground, what kind, which record and which revision');
select is((select (e ->> 'read_at')::timestamptz from row_of_pia),
          (select read_at from public.client_record_reads where reader_member_id = pg_temp.u(204)), 'and exactly when');
select is((select string_agg(e ->> 'reader_name', ',') from jsonb_array_elements(
             pg_temp.run_as(3, pg_temp.reads_sql(null, 208))::jsonb -> 'items') e), 'Lea Example',
          'a reader who left the business still stands in the list, by name');
select unalike(pg_temp.run_as(1, pg_temp.reads_sql(205, null)), '%mark%', 'no note and no purpose stands in the list');
insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
values (pg_temp.u(102), pg_temp.u(212), 'records', pg_temp.u(211), 'administrator');
select is(pg_temp.run_as(3, q), '{"next": null, "items": []}', 'to the holder nothing stands under ' || what)
  from (values (1, 'a client who does not exist', pg_temp.reads_sql(299, null)), (2, 'a client of another business', pg_temp.reads_sql(212, null)),
               (3, 'a reader who does not exist', pg_temp.reads_sql(null, 299)), (4, 'a reader of another business', pg_temp.reads_sql(null, 211))
       ) t(n, what, q) order by n;
select is(pg_temp.run_as(3, pg_temp.reads_sql(212, null, null, 102)), pg_temp.closed(), 'the right ends at the business it was given in');
select is(pg_temp.run_as(11, pg_temp.reads_sql(205, null, null, 102)), '{"next": null, "items": []}',
          'the other business''s owner finds nothing of this one''s client');
select is((select count(*)::int from public.client_record_reads where workspace_id = pg_temp.u(101)), 2, 'and reading the list is no read of a record');

-- ── the pages ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- Dan's reads: 120 at one and the same time, one of them by Lea; 7 later and 9 earlier, by Pia
insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach, read_at)
select pg_temp.u(101), pg_temp.u(206), 'records', case when n = 1 then pg_temp.u(208) else pg_temp.u(204) end, 'assignment',
       timestamptz '2026-11-01 10:00:00.123456+00'
         + case when n <= 120 then interval '0' when n <= 127 then interval '1 day' else interval '-1 day' end
  from generate_series(1, 136) n;
-- every page of a question, in the order they came: the page, the place in it and the read; [p_between] is run after the first
create function pg_temp.pages(p_member int, p_reader int, p_between text default null)
returns table (page int, id uuid) language plpgsql as $f$
declare
  v jsonb;
  v_after jsonb;
begin
  for i in 1..20 loop
    v := pg_temp.run_as(3, pg_temp.reads_sql(p_member, p_reader, v_after))::jsonb;
    return query select i, (e ->> 'id')::uuid from jsonb_array_elements(v -> 'items') with ordinality t(e, n) order by n;
    if i = 1 and p_between is not null then execute p_between; end if;
    v_after := nullif(v -> 'next', 'null'::jsonb);
    exit when v_after is null;
  end loop;
end $f$;
create temp table by_client as select row_number() over () as n, p.* from pg_temp.pages(206, null) p;
select is((select string_agg(c::text, ',' order by page) from (select page, count(*) c from by_client group by page) x), '50,50,36',
          'Dan''s 136 reads come in pages of fifty');
select is((select count(distinct id)::int from by_client), 136, 'no read is lost or repeated among 120 of one time');
select is((select array_agg(id order by n) from by_client),
          (select array_agg(id order by read_at desc, id desc) from public.client_record_reads where member_id = pg_temp.u(206)),
          'and they come newest first');
create temp table by_reader as select row_number() over () as n, p.* from pg_temp.pages(null, 204) p;
select is((select array_agg(id order by n) from by_reader),
          (select array_agg(id order by read_at desc, id desc) from public.client_record_reads where reader_member_id = pg_temp.u(204)),
          'Pia''s 136 reads of two clients come the same way');
create temp table while_read as select row_number() over () as n, p.* from pg_temp.pages(206, null,
  format('insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach) values (%L, %L, %L, %L, %L)',
         pg_temp.u(101), pg_temp.u(206), 'records', pg_temp.u(204), 'assignment')) p;
select is((select array_agg(id order by n) from while_read), (select array_agg(id order by n) from by_client),
          'a read made while the pages are turned moves none of them');
delete from by_client;
insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
select pg_temp.u(101), pg_temp.u(203), 'records', pg_temp.u(204), 'assignment' from generate_series(1, 50);
select is(pg_temp.run_as(3, pg_temp.reads_sql(203, null))::jsonb -> 'next', 'null'::jsonb, 'a list of exactly fifty has no next page');

-- ── the export ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(n, pg_temp.export_sql(930 + n, 205, 'She asked')), pg_temp.closed(), 'no export for ' || who)
  from (values (3, 'the holder of the list of reads'), (4, 'the practitioner who reads the record'), (5, 'the client herself'),
               (7, 'an administrator of the business'), (8, 'a record administrator who left'), (10, 'a person outside'),
               (11, 'the owner of another business')) t(n, who) order by n;
select is(pg_temp.run_as(2, pg_temp.export_sql(942, 205, 'She asked'), true), pg_temp.closed(), 'an assistant never exports');
select is(pg_temp.run_as(2, pg_temp.export_sql(943, 212, 'She asked')), pg_temp.closed(), 'a client of another business is refused');
select is(pg_temp.run_as(2, pg_temp.export_sql(944, 299, 'She asked')), pg_temp.closed(), 'like one who does not exist');
select is(pg_temp.run_as(2, pg_temp.export_sql(945, 205, r)), 'ERR DKO01 an export names its reason in 1 to 500 characters export_reason',
          'an export with ' || what || ' is refused')
  from (values (1, 'no reason', null), (2, 'a blank reason', '   '), (3, 'a reason too long', repeat('x', 501))) t(n, what, r) order by n;
select is((select count(*)::int from public.client_record_exports), 0, 'and none of it is kept as an export');
select is((select count(*)::int from public.client_record_reads where read_kind = 'export'), 0, 'nor as a read');

create temp table handed as select pg_temp.run_as(2, pg_temp.export_sql(950, 205, '  She asked for it  '))::jsonb as e;
select is((select array_agg(k order by k) from handed, jsonb_object_keys(e) k),
          array['assignments', 'consents', 'exported_at', 'id', 'left_out', 'member_id', 'notes', 'reason', 'records', 'replayed'],
          'the administrator''s export answers the record, notes, consents, assignments and what is left out');
select is((select string_agg(n ->> 'body', '|' order by (n ->> 'revision')::int) from handed, jsonb_array_elements(e -> 'notes') n),
          'Zqmarkednote first|Zqmarkednote second', 'with every revision of a note');
select is((select (e -> 'records' -> 0 ->> 'purpose') || ',' || (e -> 'consents' -> 0 ->> 'purpose') || ','
                  || (e -> 'assignments' -> 0 ->> 'assignee_member_id') from handed),
          'Purposemark,Photos,' || pg_temp.u(204), 'the record, the consent and the assignment');
select is((select jsonb_array_length(e -> 'records') || ',' || jsonb_array_length(e -> 'consents') || ','
                  || jsonb_array_length(e -> 'assignments') from handed), '1,1,1', 'of this client and of no other');
select is((select to_jsonb(x) - 'id' - 'exported_at' - public.system_column_names() from public.client_record_exports x),
          jsonb_build_object('workspace_id', pg_temp.u(101), 'request_id', pg_temp.u(950), 'member_id', pg_temp.u(205),
            'exported_by_member_id', pg_temp.u(202), 'reason', 'She asked for it',
            'revision_ids', (select jsonb_agg(id order by note_id, revision) from public.client_record_note_revisions
                              where record_id = pg_temp.u(401))),
          'who exported, for whom, why and which revisions is kept, and no content');
select is((select jsonb_build_array(e -> 'reach', e -> 'reader_member_id', e -> 'record_id', jsonb_array_length(e -> 'revision_ids'))
             from jsonb_array_elements(pg_temp.run_as(3, pg_temp.reads_sql(205, null))::jsonb -> 'items') e
            where e ->> 'read_kind' = 'export'),
          jsonb_build_array('administrator', pg_temp.u(202), null, 2), 'the export stands in the list of reads as a kind of its own');
select unalike((select string_agg(r::text, ' ') from public.purchase_requests r where r.workspace_id = pg_temp.u(101)), '%mark%',
               'no content is kept with a request');

-- a repeat: one export, and one more read each time content is handed out
create function pg_temp.kept() returns text language sql as $f$
  select (select count(*) from public.client_record_exports where member_id = pg_temp.u(205)) || ' export, reads of '
         || (select string_agg(cardinality(revision_ids)::text, ',' order by cardinality(revision_ids))
               from public.client_record_reads where member_id = pg_temp.u(205) and read_kind = 'export')
$f$;
select is(pg_temp.kept(), '1 export, reads of 2', 'the first call leaves one export and one read with its two revisions');
select is((select pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'She asked for it'))::jsonb), (select e || '{"replayed": true}' from handed),
          'the same request sent again answers the same export');
select is(pg_temp.kept(), '1 export, reads of 2,2', 'which stays one export and is a second read');
select alike(pg_temp.run_as(2, pg_temp.export_sql(950, 206, 'She asked for it')), 'ERR DKG07%', 'the same request for another client is refused');
select alike(pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'Another reason')), 'ERR DKG07%', 'and the same request for another reason');
select alike(pg_temp.run_as(1, pg_temp.export_sql(950, 205, 'She asked for it')), 'ERR DKG31%', 'and the same request sent by someone else');
select is(pg_temp.kept(), '1 export, reads of 2,2', 'and none of them leaves a read');
do $d$ begin
  perform pg_temp.run_as(1, format('select public.client_record_note_write_v1(%L, %L, %L, %L, 2, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(906), pg_temp.u(401), pg_temp.u(451), 'operational', 'Zqmarkednote third'));
  perform pg_temp.run_as(1, format('select public.client_record_update_v1(%L, %L, %L, 1, %L)::text', pg_temp.u(101),
    pg_temp.u(907), pg_temp.u(401), '{"state": "archived"}'));
end $d$;
create temp table again as select pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'She asked for it'))::jsonb as e;
select is((select e -> 'records' -> 0 ->> 'state' from again), 'archived', 'a repeat is built afresh: it says what the record is now');
select is((select jsonb_array_length(e -> 'notes') from again), 3, 'and hands over the revision written in between');
select is(pg_temp.kept(), '1 export, reads of 2,2,3', 'still one export, and a read of its own');
select is((select to_jsonb(revision_ids) from public.client_record_reads where read_kind = 'export' and cardinality(revision_ids) = 3),
          (select jsonb_agg(n -> 'id' order by (n ->> 'revision')::int) from again, jsonb_array_elements(e -> 'notes') n),
          'which names the revisions this very answer showed, the new one among them');
select is((select cardinality(revision_ids) from public.client_record_exports), 2, 'the export keeps the revisions of the first answer');
delete from public.workspace_role_members where member_id = pg_temp.u(202);
select is(pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'She asked for it')), pg_temp.closed(),
          'the right taken away, an answered request is refused');
select is(pg_temp.kept(), '1 export, reads of 2,2,3', 'and leaves no row');
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), pg_temp.u(301), pg_temp.u(202));
select alike(pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'She asked for it')), '{%', 'and answered again once it is given back');
update public.members set status = 'paused' where id = pg_temp.u(202);
select is(pg_temp.run_as(2, pg_temp.export_sql(950, 205, 'She asked for it')), pg_temp.closed(), 'a member who is not active is refused');
update public.members set status = 'active' where id = pg_temp.u(202);
select is(jsonb_array_length(pg_temp.run_as(2, pg_temp.export_sql(951, 205, 'She asked again'))::jsonb -> 'notes'), 3,
          'a new request is an export of its own');

-- what is left out
create temp table dan as select pg_temp.run_as(2, pg_temp.export_sql(952, 206, 'He asked'))::jsonb as e;
select is((select string_agg(x ->> 'what', ',' order by n) from dan, jsonb_array_elements(e -> 'left_out') with ordinality t(x, n)),
          'holds,reads', 'the holds and the list of reads are named as left out');
do $d$ begin perform pg_temp.run_as(2, format('select public.client_record_hold_place_v1(%L, %L, null, %L)::text', pg_temp.u(101),
  pg_temp.u(908), 'Holdmark')); end $d$;
select is((select count(*)::int from public.client_record_holds where workspace_id = pg_temp.u(101)), 1, 'a hold is placed');
select is(pg_temp.run_as(2, pg_temp.export_sql(953, 206, 'He asked again'))::jsonb - 'id' - 'exported_at' - 'reason',
          (select e - 'id' - 'exported_at' - 'reason' from dan), 'and the export says word for word what it said before');
select is((select e -> 'left_out' from dan), (select e -> 'left_out' from again), 'the same words for every client');

-- ── what the client sees of it ──────────────────────────────────────────────────────────────────────────────────────
create temp table own as select pg_temp.run_as(5, format('select public.export_my_data(%L)::text', pg_temp.u(101)))::jsonb as e;
select is((select string_agg(x ->> 'reason', '|' order by x ->> 'reason') from own, jsonb_array_elements(e -> 'client_record_exports') x),
          'She asked again|She asked for it', 'Carla''s own export shows that her record was exported, and why');
select is((select count(*)::int from own, jsonb_array_elements(e -> 'client_record_reads') x where x ->> 'read_kind' = 'export'), 5,
          'and among who read it, every time it was handed out');
select is(jsonb_array_length((pg_temp.run_as(4, format('select public.export_my_data(%L)::text', pg_temp.u(101)))::jsonb) -> 'client_record_exports'),
          0, 'another person''s own export shows none of it');

-- ── the workbook ────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.workbook(n int) returns text[] language sql as $f$
  select array_agg(x ->> 'table' order by x ->> 'table') from jsonb_array_elements(
    pg_temp.run_as(n, format('select public.export_workspace_records(%L)::text', pg_temp.u(101)))::jsonb) x
   where x ->> 'table' like 'client_record%'
$f$;
select is(pg_temp.workbook(9), null, 'whoever exports the business''s data writes no table of the client records');
select is(pg_temp.workbook(1), array['client_record_disposals', 'client_record_exports', 'client_record_holds'],
          'the owner''s workbook carries the disposals, the exports and the holds, never the records or who read them');

-- ── kept as it was written ──────────────────────────────────────────────────────────────────────────────────────────
select throws_ok(q, 'DKO01', 'a client record keeps its history', what)
  from (values (1, 'an export is never rewritten', $$update public.client_record_exports set reason = 'Other'$$),
               (2, 'nor deleted on its own', 'delete from public.client_record_exports')) t(n, what, q) order by n;

-- ── the text of a note stands nowhere else ──────────────────────────────────────────────────────────────────────────
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 3500, 1000);
select unalike(pg_temp.run_as(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(205), '2026-08')),
               'ERR%', 'Carla is invoiced');
-- whether the answer of [p_sql] to person n holds the marked text; a refusal is said, so that none passes for an empty answer
create function pg_temp.holds(n int, p_sql text) returns text language sql as $f$
  select case when a like 'ERR%' then a when a ilike '%zqmarkednote%' then 'marked' else 'without' end
    from (select pg_temp.run_as(n, p_sql) a) x
$f$;
select is(pg_temp.holds(1, format('select public.client_record_read_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(401))), 'marked',
          'the marked text is found where it belongs');
select is(pg_temp.holds(p, q), 'without', 'the note stands not in ' || what)
  from (values
    (1, 1, 'the issued invoice and its snapshot', 'select jsonb_agg(to_jsonb(i))::text from public.invoices i'),
    (2, 9, 'the money files'' source', format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101),
       public.workspace_today(pg_temp.u(101)) - 300, public.workspace_today(pg_temp.u(101)))),
    (3, 5, 'the client''s statement', format('select public.member_statement(%L, %L)::text', pg_temp.u(205), '2026-08')),
    (4, 1, 'the owner''s workbook', format('select public.export_workspace_records(%L)::text', pg_temp.u(101))),
    (5, 1, 'the exported configuration', format('select public.export_workspace_configuration(%L)::text', pg_temp.u(101))),
    (6, 9, 'the directory''s members', 'select jsonb_agg(to_jsonb(m))::text from public.members m'),
    (7, 9, 'the directory''s profiles', 'select jsonb_agg(to_jsonb(p))::text from public.profiles p'),
    (8, 5, 'the client''s public profile', 'select to_jsonb(public.my_public_profile())::text'),
    (9, 9, 'the search for a client by its words', format('select public.session_clients_v1(%L, %L)::text', pg_temp.u(101), 'Zqmarkednote')),
    (10, 9, 'the search for an account', $$select jsonb_agg(to_jsonb(a))::text from public.search_available_accounts('Zqmarkednote') a$$),
    (11, 1, 'the search for a template', $$select to_jsonb(public.search_workspace_templates('Zqmarkednote'))::text$$),
    (12, 5, 'the client''s inbox', 'select jsonb_agg(to_jsonb(i))::text from public.my_inbox() i'),
    (13, 5, 'the client''s business inbox', 'select to_jsonb(public.my_workspace_inbox_v1())::text'),
    (14, 1, 'the events', 'select jsonb_agg(to_jsonb(e))::text from public.events e'),
    (15, 1, 'the calendar', format('select public.calendar_items(%L, now() - interval ''300 days'', now())::text', pg_temp.u(101)))
  ) t(n, p, what, q) order by n;
select ok(d is not null and d not ilike '%zqmarkednote%', 'the note stands not in the public page')
  from (select public.public_workspace_document(pg_temp.u(101))::text d) x;
-- every column of every table: whatever a function reads, it reads from here
create function pg_temp.tables_holding(p_text text) returns text[] language plpgsql as $f$
declare
  t regclass;
  v_found boolean;
  v_out text[] := '{}';
begin
  for t in select c.oid::regclass from pg_class c join pg_namespace s on s.oid = c.relnamespace
            where c.relkind = 'r' and s.nspname in ('public', 'storage', 'cron', 'net') order by 1 loop
    execute format('select exists (select 1 from %s x where x::text ilike %L)', t, '%' || p_text || '%') into v_found;
    if v_found then v_out := v_out || t::text; end if;
  end loop;
  return v_out;
end $f$;
select is(pg_temp.tables_holding('Zqmarkednote'), array['client_record_note_revisions'], 'the text of a note is kept in one table alone');

select * from finish();
rollback;
