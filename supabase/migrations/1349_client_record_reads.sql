-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one right in the catalogue, given to nobody by default but the owner; one new table; one more word a read's kind may
--  be; an index; two new functions; the read policy of a table no client is granted names the new right. An app of the
--  last release reads and writes the client records as before: it calls none of this)
--
-- The business sees who read a client's record, and hands a client their record on request.
--
--   * auditClientRecords: the right to the list of who read. It opens that list and nothing else: no record, no note, no
--     consent. Whoever administers the records does not hold it, so that the reads of an administrator are not watched
--     by that administrator alone.
--   * client_record_reads_v1: the list, by client or by reader, newest first, fifty at a time. A row says who read, of
--     whom, when, on what ground, what kind of read, which record and which revisions; never content, never the purpose
--     of a record. The next page is asked by the time and the id of the last row, so that reads of one and the same time
--     are neither lost nor repeated. Reading the list is no read of a record and leaves no row.
--   * client_record_export_v1: the record administrator's export of one client's record, for the client: the records, the
--     notes with every revision, the consents and the assignments, with a reason. client_record_exports keeps who
--     exported, for whom, when, why and which rows were handed over, by their ids; the export is a read too, of a kind
--     of its own (export).
--   * A request sent again is answered from the tables as they are now, for the rows the first answer named, and only if
--     whoever asks may still have them: the right and the client are asked again. It writes no second row. The request
--     itself keeps the id of the export and no content. What was written since is handed over by a new request, which is
--     recorded as one.
--   * What an export leaves out is one fixed list in fixed words, whatever exists: the business's holds, and who read.
--   * A person's own export carries the exports made of their record, with the reason. The workbook carries
--     client_record_exports for whoever exports the business's data and holds auditClientRecords.
-- Refusals: DKN01 the page is closed (no right, feature off, an assistant, no such client): the words of
-- client_record_closed, whether or not the client or the reader exists; DKO01 the question or the reason does not fit
-- (detail reads_question, page_key, export_reason); DKG07, DKG31 a request id used for something else or by someone else.

-- ── 1. the right ────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1267
create or replace function public.role_permission_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array[
    'manageRoles','manageMembers','manageValidation','workspaceSettings',
    'issueInvoices','viewFinances','manageDocuments','manageServices',
    'approveExpenses','viewNegotiations','manageNegotiations','paymentTermsEdit',
    'manageSites','manageBilling','manageReservations','operateKiosk','exportData',
    'designDocuments','viewPersonalData','manageIntegrations','manageConfiguration',
    'deployToProd','deployToDev','accessProd','viewAnalytics',
    'useMessages','makeReservations','viewCalendar','viewDirectory',
    'viewMyMoney','viewDocuments','managePurchases','recordOutgoingPayments',
    'manageLease','managePrivacy','viewStock','manageStock','approveStockAdjustments',
    'manageBillingCustomers','countStock','configureTill', 'overrideTillPrice', 'approveCounterDiscounts',
    'viewRoster', 'checkInSessions',
    'readClientRecords', 'writeClientRecords', 'recordClientConsent', 'administerClientRecords',
    'bookOwnAppointments', 'reserveRooms', 'auditClientRecords'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords"],"process":"workspaceAccess"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── 2. what is kept of an export ────────────────────────────────────────────────────────────────────────────────────
-- One export of one client's record: who made it, for whom, when, why, and which rows were handed over, by their ids.
-- A repeat of the request reads these ids, so that it never hands over more than this row says.
create table public.client_record_exports (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  request_id uuid not null,
  member_id uuid not null,
  exported_by_member_id uuid not null,
  reason text not null check (char_length(btrim(reason)) between 1 and 500),
  record_ids uuid[] not null default '{}',
  revision_ids uuid[] not null default '{}',
  consent_ids uuid[] not null default '{}',
  assignment_ids uuid[] not null default '{}',
  exported_at timestamptz not null default now(),
  unique (workspace_id, request_id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('client_record_exports');
create index client_record_exports_member on public.client_record_exports (workspace_id, member_id);

-- Nobody reads or writes the exports directly, nor the reads. The read policies name who oversees them, for the policy
-- manifest; the grants are taken back.
select public.ensure_table_guards('public.client_record_exports', array['auditClientRecords']);
select public.ensure_table_guards('public.client_record_reads', array['auditClientRecords']);
revoke select on public.client_record_exports, public.client_record_reads from authenticated;

-- an export is never changed, and goes only with its business or its client's row (client_record_rules)
create trigger client_record_exports_rules before update or delete on public.client_record_exports
  for each row execute function public.client_record_rules();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('client_record_exports', 'auditClientRecords');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('client_record_exports', 'client_record_exports', 'member_id', 'member');
-- END PERSONAL EXPORT ROWS

-- ── 3. who read ─────────────────────────────────────────────────────────────────────────────────────────────────────
alter table public.client_record_reads drop constraint client_record_reads_read_kind_check;
alter table public.client_record_reads add constraint client_record_reads_read_kind_check
  check (read_kind in ('record', 'records', 'consents', 'export'));
-- the reads of one reader, in the order the list gives them; those of one client are found by client_record_reads_member
create index client_record_reads_reader on public.client_record_reads (workspace_id, reader_member_id, read_at, id);

-- Who read the records of the client [p_member_id], or what the reader [p_reader_member_id] read: one of the two, newest
-- first, fifty at a time. [p_after] is the key the page before answered as next (read_at, id); null asks for the first.
-- A client or a reader the business does not have answers an empty list, like one nobody read.
create or replace function public.client_record_reads_v1(
  p_workspace_id uuid, p_member_id uuid default null, p_reader_member_id uuid default null, p_after jsonb default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  -- a technical size of one answer, not a choice of the business
  c_page constant integer := 50;
  -- the first page starts after a key no read reaches, so that every page is asked the same way
  v_at timestamptz := 'infinity';
  v_id uuid := 'ffffffff-ffff-ffff-ffff-ffffffffffff';
  v_rows public.client_record_reads[];
  v_items jsonb;
begin
  -- the refusal comes before the question is looked at: it tells nothing of the client or the reader
  perform public.command_actor(p_workspace_id, 'auditClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  if (p_member_id is null) = (p_reader_member_id is null) then
    raise exception 'the list is asked by client or by reader' using errcode = 'DKO01', detail = 'reads_question';
  end if;
  if p_after is not null then
    begin
      v_at := (p_after ->> 'read_at')::timestamptz;
      v_id := (p_after ->> 'id')::uuid;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
      v_at := null;
    end;
    if v_at is null or v_id is null then
      raise exception 'the next page is asked by the key the last one gave' using errcode = 'DKO01', detail = 'page_key';
    end if;
  end if;
  -- one statement per question, each with its index; the row past the page only says that there is a next one
  if p_member_id is not null then
    select array_agg(x.r order by (x.r).read_at desc, (x.r).id desc) into v_rows
      from (select r from public.client_record_reads r
             where r.workspace_id = p_workspace_id and r.member_id = p_member_id and (r.read_at, r.id) < (v_at, v_id)
             order by r.read_at desc, r.id desc limit c_page + 1) x;
  else
    select array_agg(x.r order by (x.r).read_at desc, (x.r).id desc) into v_rows
      from (select r from public.client_record_reads r
             where r.workspace_id = p_workspace_id and r.reader_member_id = p_reader_member_id
               and (r.read_at, r.id) < (v_at, v_id)
             order by r.read_at desc, r.id desc limit c_page + 1) x;
  end if;
  -- the reader's name, also of one who has left; null once their account carries none
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', (v_rows[n]).id, 'read_at', (v_rows[n]).read_at, 'member_id', (v_rows[n]).member_id,
           'reader_member_id', (v_rows[n]).reader_member_id,
           'reader_name', (select nullif(public.account_display_name(m.user_id), '') from public.members m
                            where m.workspace_id = p_workspace_id and m.id = (v_rows[n]).reader_member_id),
           'reach', (v_rows[n]).reach, 'read_kind', (v_rows[n]).read_kind, 'record_id', (v_rows[n]).record_id,
           'revision_ids', to_jsonb((v_rows[n]).revision_ids)) order by n), '[]'::jsonb)
    into v_items
    from generate_series(1, least(coalesce(cardinality(v_rows), 0), c_page)) n;
  return jsonb_build_object('items', v_items,
    'next', case when cardinality(v_rows) > c_page
                 then jsonb_build_object('read_at', (v_rows[c_page]).read_at, 'id', (v_rows[c_page]).id) end);
end;
$fn$;
revoke execute on function public.client_record_reads_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.client_record_reads_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── 4. the export ───────────────────────────────────────────────────────────────────────────────────────────────────
-- The record of the client [p_member_id], for the client, with [p_reason]. The rows handed over are named once, in the
-- export that is kept; the answer is then built from the tables, for the first request and for a repeat alike.
create or replace function public.client_record_export_v1(
  p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  -- asked at every call, before the request is looked up: a right taken away refuses an answered request too
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text := md5(jsonb_build_array(p_member_id, v_reason)::text);
  v_done jsonb;
  v_e public.client_record_exports;
begin
  if not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_export', v_digest);
  if v_done is null then
    if char_length(v_reason) not between 1 and 500 then
      raise exception 'an export names its reason in 1 to 500 characters' using errcode = 'DKO01', detail = 'export_reason';
    end if;
    insert into public.client_record_exports (workspace_id, request_id, member_id, exported_by_member_id, reason,
                                              record_ids, revision_ids, consent_ids, assignment_ids)
    values (p_workspace_id, p_request_id, p_member_id, v_me, v_reason,
            array(select r.id from public.client_records r
                   where r.workspace_id = p_workspace_id and r.member_id = p_member_id order by r.created_at, r.id),
            array(select n.id from public.client_record_note_revisions n
                   where n.workspace_id = p_workspace_id and n.member_id = p_member_id order by n.note_id, n.revision),
            array(select c.id from public.client_record_consents c
                   where c.workspace_id = p_workspace_id and c.member_id = p_member_id order by c.purpose, c.version),
            array(select a.id from public.client_record_assignments a
                   where a.workspace_id = p_workspace_id and a.member_id = p_member_id order by a.assigned_at, a.id))
    returning * into v_e;
    insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach, revision_ids)
    values (p_workspace_id, p_member_id, 'export', v_me, 'administrator', v_e.revision_ids);
    perform public.request_finish(p_workspace_id, p_request_id, 'client_record_export', v_digest,
                                  jsonb_build_object('id', v_e.id));
  else
    select * into v_e from public.client_record_exports e
     where e.id = (v_done ->> 'id')::uuid and e.workspace_id = p_workspace_id and e.member_id = p_member_id;
    if v_e.id is null then
      perform public.client_record_closed();
    end if;
  end if;
  return jsonb_build_object(
    'id', v_e.id, 'member_id', v_e.member_id, 'exported_at', v_e.exported_at, 'reason', v_e.reason,
    'replayed', v_done is not null,
    'records', (select coalesce(jsonb_agg(jsonb_build_object(
                         'id', r.id, 'purpose', r.purpose, 'category', r.category, 'state', r.state, 'revision', r.revision,
                         'retention_policy_id', r.retention_policy_id, 'retention_policy_version', r.retention_policy_version,
                         'author_member_id', r.author_member_id, 'created_at', r.created_at) order by r.created_at, r.id), '[]'::jsonb)
                  from public.client_records r where r.id = any (v_e.record_ids)),
    'notes', (select coalesce(jsonb_agg(jsonb_build_object(
                       'id', n.id, 'record_id', n.record_id, 'note_id', n.note_id, 'revision', n.revision,
                       'corrects_revision', n.corrects_revision, 'category', n.category, 'body', n.body,
                       'author_member_id', n.author_member_id, 'written_by_member_id', n.written_by_member_id,
                       'written_at', n.written_at) order by n.note_id, n.revision), '[]'::jsonb)
                from public.client_record_note_revisions n where n.id = any (v_e.revision_ids)),
    'consents', (select coalesce(jsonb_agg(jsonb_build_object(
                          'id', c.id, 'purpose', c.purpose, 'document_version', c.document_version, 'version', c.version,
                          'decision', c.decision, 'source', c.source, 'evidence', c.evidence, 'effective_at', c.effective_at,
                          'recorded_by_member_id', c.recorded_by_member_id) order by c.purpose, c.version), '[]'::jsonb)
                   from public.client_record_consents c where c.id = any (v_e.consent_ids)),
    'assignments', (select coalesce(jsonb_agg(jsonb_build_object(
                             'id', a.id, 'assignee_member_id', a.assignee_member_id,
                             'assigned_by_member_id', a.assigned_by_member_id, 'assigned_at', a.assigned_at,
                             'ended_at', a.ended_at, 'ended_by_member_id', a.ended_by_member_id)
                             order by a.assigned_at, a.id), '[]'::jsonb)
                      from public.client_record_assignments a where a.id = any (v_e.assignment_ids)),
    -- the same list in the same words for every client: it says what an export never carries, not what there is
    'left_out', jsonb_build_array(
      jsonb_build_object('what', 'holds', 'note', 'whether the business has to keep a record longer is never part of an export'),
      jsonb_build_object('what', 'reads', 'note', 'who read a record is in the export the person makes of their own data')));
end;
$fn$;
revoke execute on function public.client_record_export_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.client_record_export_v1(uuid, uuid, uuid, text) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1349);
