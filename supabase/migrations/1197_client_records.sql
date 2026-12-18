-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row with its template field; four rights in the catalogue; one setting; six tables; five columns on
--  retention_policies, each with a default that keeps what is stored; the setup step, level
--  and assistant catalogues and the builtin association template restated as generated; new functions only; nothing
--  stored changes)
--
-- #4182 (CR1, database and domain) -- a customer's client record, behind the feature clientRecords (off by default).
--   * client_records: one record of a customer (a members row of the business, a billing-only customer included) for one
--     purpose, operational or sensitive, with its author, its revision and its state (active, archived), and the
--     retention policy and policy version it is kept under. A sensitive record is never written without a policy.
--   * client_record_note_revisions: a note is its revisions, append-only. A revision keeps its body, its category (the
--     note's, fixed at its first revision), the note's author, who wrote this revision and which revision it corrects.
--     An edit names the revision it was read at; two edits from one revision: one is written, the other refused (DKO05),
--     and the first stays in the history.
--   * client_record_consents: a customer's decision for one purpose and one exact document version, numbered per
--     customer and purpose: given, refused or withdrawn, recorded by staff (with its evidence: paper, e-mail) or by the
--     customer themselves. A withdrawal is a new version; the earlier ones stay. client_consent_given answers whether
--     the latest decision for that purpose gives that very document version: a new version is never covered by an old
--     acceptance.
--   * client_record_assignments: the record administrator's explicit assignment of a practitioner (a member) to a
--     customer; ended, never deleted.
--   * client_record_reads: every read of a client record, its list or its consents: who, of whom, by which path, which
--     revisions were shown; never the content. A table of its own rather than a category of data_access_log: that log
--     is read by whoever manages the members and by the subject without the record's rights, and has no record or
--     revision ids; the reads of a client record are read by the record administrator (and by CR2's audit right).
--   * The access rule is ONE function, client_record_access, used by every read and every write: the record
--     administrator (administerClientRecords) reads everything; whoever holds readClientRecords reads a customer's
--     operational notes while they have an appointment with the customer to come, or within the window after their last
--     one (the setting client_records.access_window_months, 12 by default); outside it only an explicit assignment
--     opens the record. A sensitive note is read only by its author, an assigned practitioner and the administrator,
--     never by an appointment alone. An assistant acting for a person reads and writes nothing here.
--   * No table is read directly: every read goes through a reader that records it. A refusal says only that the page is
--     closed to the person (DKN01), the same whether the record exists, belongs to another business or is out of reach.
--   * Retention: retention_policies gain a version (raised by every change of their terms, whichever door), an
--     effective date, a category, the clock's start (the last contact with the customer, or the record's own date) and
--     the end action (anonymise by default, erase, archive). Nothing here disposes of anything: a record without a
--     policy is listed as needing review.
--   * client_record_holds: a hold on one client record or on every record of the business, with its reason, placed and
--     released (once, with a reason) only by the record administrator; never deleted. The books' retention_holds are
--     left as they were. client_record_held answers whether a record is held: whatever disposes of a client record
--     (CR2) asks it first, and the administrator's list of a customer's records says which are held.
--   * Commands (request id, digest, replay; expected revision where a row is changed): client_record_create_v1,
--     client_record_update_v1, client_record_note_write_v1, client_consent_record_v1, client_record_assign_v1,
--     retention_policy_terms_v1, client_record_hold_place_v1, client_record_hold_release_v1.
--   * Rights: readClientRecords, writeClientRecords, recordClientConsent, administerClientRecords, none an admin default:
--     billing grants, rosters, finances and membership give none of them.
-- Refusals: DKN01 the page is closed (no right, no scope, feature off, assistant); DKO01 a rule of the record (detail
-- names it); DKO05 changed since it was read; DKX06 a policy is missing or does not fit; DKG07 a request id reused.
-- An app of the last release reads and writes everything as before: it calls none of this.

-- ── 1. the feature, the rights, the setting ─────────────────────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('clientRecords', null, false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- restates 1097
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
    'readClientRecords', 'writeClientRecords', 'recordClientConsent', 'administerClientRecords'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords"],"process":"workspaceAccess"}'),
('workspace.feature_flags.clientRecords', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"documentsInformation"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('client_records.access_window_months', 'int', '12'::jsonb, 0, 120, 'months', 'business', array['workspace'], 'administerClientRecords', null, true, null, 'client records (#4182)', 'For how many months after their last appointment with a customer a practitioner still reads the customer''s client record. 0: only while an appointment is to come. Outside it, only an assignment by the record administrator opens the record.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 2. the retention policy and the hold, ready for the client records ──────────────────────────────────────────────
-- audience: all row readers (the policy's terms, read with the policy by whoever reads the policies)
-- every policy kept from before reads version 1, operational, clocked from the last contact, anonymised at its end; its
-- name, period and basis stay as they were
-- BEGIN UPGRADE 1197_client_records.sql
alter table public.retention_policies
  add column version integer not null default 1 check (version >= 1),
  add column effective_from date,
  add column category text not null default 'operational' check (category in ('operational', 'sensitive')),
  add column clock_start text not null default 'last_contact' check (clock_start in ('last_contact', 'record_date')),
  add column end_action text not null default 'anonymise' check (end_action in ('anonymise', 'erase', 'archive'));
-- END UPGRADE

-- a change of what a policy keeps, or how, is a new version, whichever door it came through
create or replace function public.retention_policies_version()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if (new.period_months, new.basis, new.effective_from, new.category, new.clock_start, new.end_action)
     is distinct from (old.period_months, old.basis, old.effective_from, old.category, old.clock_start, old.end_action) then
    new.version := old.version + 1;
  else
    new.version := old.version;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.retention_policies_version() from public, anon, authenticated;
create trigger retention_policies_version before update on public.retention_policies
  for each row execute function public.retention_policies_version();

-- ── 3. the records ──────────────────────────────────────────────────────────────────────────────────────────────────
create table public.client_records (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  purpose text not null check (char_length(btrim(purpose)) between 1 and 200),
  category text not null check (category in ('operational', 'sensitive')),
  retention_policy_id uuid references public.retention_policies (id),
  retention_policy_version integer,
  state text not null default 'active' check (state in ('active', 'archived')),
  author_member_id uuid not null,
  revision integer not null default 1 check (revision >= 1),
  created_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  foreign key (workspace_id, author_member_id) references public.members (workspace_id, id) on delete cascade,
  constraint client_records_sensitive_policy check (category = 'operational' or retention_policy_id is not null),
  constraint client_records_policy_version check ((retention_policy_id is null) = (retention_policy_version is null))
);
select public.ensure_system_columns('client_records');
create index client_records_member on public.client_records (workspace_id, member_id);

create table public.client_record_note_revisions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  record_id uuid not null,
  member_id uuid not null,
  note_id uuid not null,
  revision integer not null check (revision >= 1),
  category text not null check (category in ('operational', 'sensitive')),
  body text not null check (char_length(btrim(body)) between 1 and 20000),
  corrects_revision integer,
  author_member_id uuid not null,
  written_by_member_id uuid not null,
  written_at timestamptz not null default now(),
  unique (note_id, revision),
  foreign key (workspace_id, record_id) references public.client_records (workspace_id, id) on delete cascade,
  constraint client_record_note_revisions_corrects check ((revision = 1) = (corrects_revision is null)
                                                          and (corrects_revision is null or corrects_revision = revision - 1))
);
select public.ensure_system_columns('client_record_note_revisions');
create index client_record_note_revisions_record on public.client_record_note_revisions (record_id, note_id, revision);

create table public.client_record_consents (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  purpose text not null check (char_length(btrim(purpose)) between 1 and 200),
  document_version text not null check (char_length(btrim(document_version)) between 1 and 100),
  version integer not null check (version >= 1),
  decision text not null check (decision in ('given', 'refused', 'withdrawn')),
  source text not null check (source in ('staff', 'subject')),
  evidence text check (evidence is null or char_length(btrim(evidence)) between 1 and 500),
  effective_at timestamptz not null default now(),
  recorded_by_member_id uuid not null,
  unique (workspace_id, member_id, purpose, version),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  -- staff record what the customer gave elsewhere, and say where; the customer's own decision needs no evidence
  constraint client_record_consents_evidence check ((source = 'staff') = (evidence is not null))
);
select public.ensure_system_columns('client_record_consents');

create table public.client_record_assignments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  assignee_member_id uuid not null,
  assigned_by_member_id uuid not null,
  assigned_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by_member_id uuid,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  foreign key (workspace_id, assignee_member_id) references public.members (workspace_id, id) on delete cascade,
  constraint client_record_assignments_end check ((ended_at is null) = (ended_by_member_id is null))
);
select public.ensure_system_columns('client_record_assignments');
create unique index client_record_assignments_active on public.client_record_assignments (workspace_id, member_id, assignee_member_id)
  where ended_at is null;

create table public.client_record_reads (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  record_id uuid,
  read_kind text not null check (read_kind in ('record', 'records', 'consents')),
  reader_member_id uuid not null,
  reach text not null check (reach in ('administrator', 'author', 'assignment', 'appointment_upcoming', 'appointment_window',
                                       'consent_staff', 'subject')),
  revision_ids uuid[] not null default '{}',
  read_at timestamptz not null default now(),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('client_record_reads');
create index client_record_reads_member on public.client_record_reads (workspace_id, member_id, read_at);

-- A hold on the client records: on one record ([record_id]), or on every record of the business (null). It is released
-- once, with its reason, and never deleted but with its business or its record.
create table public.client_record_holds (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  record_id uuid,
  reason text not null check (char_length(btrim(reason)) between 1 and 500),
  placed_by_member_id uuid not null,
  placed_at timestamptz not null default now(),
  released_at timestamptz,
  released_by_member_id uuid,
  release_reason text check (release_reason is null or char_length(btrim(release_reason)) between 1 and 500),
  foreign key (workspace_id, record_id) references public.client_records (workspace_id, id) on delete cascade,
  constraint client_record_holds_release check ((released_at is null) = (released_by_member_id is null)
                                                and (released_at is null) = (release_reason is null))
);
select public.ensure_system_columns('client_record_holds');
create unique index client_record_holds_in_place
  on public.client_record_holds (workspace_id, coalesce(record_id, '00000000-0000-0000-0000-000000000000'::uuid))
  where released_at is null;

-- Nobody reads or writes these tables directly: every read goes through a reader that records it, every write through
-- its command. The read policy names the administrator for the policy manifest; the grant is taken back.
select public.ensure_table_guards('public.client_records', array['administerClientRecords']);
select public.ensure_table_guards('public.client_record_note_revisions', array['administerClientRecords']);
select public.ensure_table_guards('public.client_record_consents', array['administerClientRecords']);
select public.ensure_table_guards('public.client_record_assignments', array['administerClientRecords']);
select public.ensure_table_guards('public.client_record_reads', array['administerClientRecords']);
select public.ensure_table_guards('public.client_record_holds', array['administerClientRecords']);
revoke select on public.client_records, public.client_record_note_revisions, public.client_record_consents,
  public.client_record_assignments, public.client_record_reads, public.client_record_holds from authenticated;

-- ── 4. what never changes ───────────────────────────────────────────────────────────────────────────────────────────
-- A revision, a consent and a read are never changed; a record keeps its customer, author, category and creation; an
-- assignment is only ended, and a hold only released, once. Nothing is deleted but with its business or its customer's
-- row.
create or replace function public.client_record_rules()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_kept text[] := public.system_column_names();
begin
  if tg_op = 'DELETE' then
    -- only as part of removing the business or the customer's row, never on its own
    if pg_trigger_depth() > 1 then
      return old;
    end if;
    raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
  end if;
  -- each table's own columns are read only in its own branch: a row of another table has none of them
  if tg_table_name = 'client_records' then
    if (new.workspace_id, new.member_id, new.author_member_id, new.category, new.created_at)
       is not distinct from (old.workspace_id, old.member_id, old.author_member_id, old.category, old.created_at) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_assignments' then
    if (to_jsonb(old) ->> 'ended_at') is null
       and (to_jsonb(new) - 'ended_at' - 'ended_by_member_id' - v_kept)
           is not distinct from (to_jsonb(old) - 'ended_at' - 'ended_by_member_id' - v_kept) then
      return new;
    end if;
  elsif tg_table_name = 'client_record_holds' then
    if (to_jsonb(old) ->> 'released_at') is null
       and (to_jsonb(new) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept)
           is not distinct from (to_jsonb(old) - 'released_at' - 'released_by_member_id' - 'release_reason' - v_kept) then
      return new;
    end if;
  end if;
  raise exception 'a client record keeps its history' using errcode = 'DKO01', detail = 'history_kept';
end;
$fn$;
revoke execute on function public.client_record_rules() from public, anon, authenticated;
create trigger client_records_rules before update or delete on public.client_records
  for each row execute function public.client_record_rules();
create trigger client_record_note_revisions_rules before update or delete on public.client_record_note_revisions
  for each row execute function public.client_record_rules();
create trigger client_record_consents_rules before update or delete on public.client_record_consents
  for each row execute function public.client_record_rules();
create trigger client_record_assignments_rules before update or delete on public.client_record_assignments
  for each row execute function public.client_record_rules();
create trigger client_record_reads_rules before update or delete on public.client_record_reads
  for each row execute function public.client_record_rules();
create trigger client_record_holds_rules before update or delete on public.client_record_holds
  for each row execute function public.client_record_rules();

-- Whether the record [p_record_id] is held: a hold in place on it, or on every record of its business. Whatever disposes
-- of a client record asks this first, and a held record is never disposed of.
create or replace function public.client_record_held(p_workspace_id uuid, p_record_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.client_record_holds h
                  where h.workspace_id = p_workspace_id and h.released_at is null
                    and (h.record_id is null or h.record_id = p_record_id))
$fn$;
revoke execute on function public.client_record_held(uuid, uuid) from public, anon, authenticated;

-- The customer a client-record command is about: their member row of this business (a billing-only customer included),
-- answered as its id and business only, or no row. Every client-record function asks this one question.
create or replace function public.client_record_customer(p_workspace_id uuid, p_member_id uuid)
returns table (id uuid, workspace_id uuid) language sql stable security definer set search_path = public as $fn$
  select c.id, c.workspace_id from public.members c where c.workspace_id = p_workspace_id and c.id = p_member_id
$fn$;
revoke execute on function public.client_record_customer(uuid, uuid) from public, anon, authenticated;

-- ── 5. the access rule: one function, every read and every write ────────────────────────────────────────────────────
-- The path by which the signed-in person reaches the customer [p_member_id]'s client record for a note of [p_category]
-- written by [p_author_member_id] (null: any note, or a new one), or null when the page is closed to them.
create or replace function public.client_record_access(
  p_workspace_id uuid, p_member_id uuid, p_category text default 'operational', p_author_member_id uuid default null)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_months integer;
begin
  if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'clientRecords') then
    return null;
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    return null;
  end if;
  if public.has_permission(p_workspace_id, 'administerClientRecords') then
    return 'administrator';
  end if;
  if not public.has_permission(p_workspace_id, 'readClientRecords') then
    return null;
  end if;
  if p_author_member_id = v_me then
    return 'author';
  end if;
  if exists (select 1 from public.client_record_assignments a
              where a.workspace_id = p_workspace_id and a.member_id = p_member_id and a.assignee_member_id = v_me
                and a.ended_at is null) then
    return 'assignment';
  end if;
  if p_category is distinct from 'operational' then
    return null;
  end if;
  v_months := (public.setting_value(p_workspace_id, 'client_records.access_window_months') #>> '{}')::integer;
  -- the reader's own appointments with the customer, as a linked practitioner: kept, neither cancelled nor expired, and
  -- booked by someone other than the reader (the customer, a scheduler), or attended with a check-in the reader did not
  -- make. A booking the reader made themself, and nothing more, opens nothing.
  return (select case when max(s.ends_at) >= now() then 'appointment_upcoming'
                      when max(s.starts_at) >= now() - make_interval(months => v_months) then 'appointment_window' end
            from public.sessions s
            join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = s.practitioner_id
           where s.workspace_id = p_workspace_id and s.origin = 'appointment'
             and s.state not in ('draft', 'cancelled', 'expired')
             and b.member_id = p_member_id and b.state in ('booked', 'held', 'attended', 'no_show')
             and p.member_id = v_me
             and (b.created_by_user is distinct from auth.uid()
                  or (b.state = 'attended' and b.checked_in_by is distinct from v_me)));
end;
$fn$;
revoke execute on function public.client_record_access(uuid, uuid, text, uuid) from public, anon, authenticated;

-- the refusal of every closed page: it never says whether a record exists
create or replace function public.client_record_closed()
returns void language plpgsql immutable set search_path = public as $fn$
begin
  raise exception 'this page is closed to you' using errcode = 'DKN01';
end;
$fn$;
revoke execute on function public.client_record_closed() from public, anon, authenticated;

-- the reader's own member row, for the read record
create or replace function public.client_record_reader(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select m.id from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'
$fn$;
revoke execute on function public.client_record_reader(uuid) from public, anon, authenticated;

-- ── 6. the readers: each read is recorded ───────────────────────────────────────────────────────────────────────────
-- One record with the latest revision of each note the reader may read: a sensitive record by its own access (the
-- administrator, an assignment, its author), an operational one also around the reader's appointments.
create or replace function public.client_record_read_v1(p_workspace_id uuid, p_record_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_r public.client_records;
  v_path text;
  v_notes jsonb;
  v_ids uuid[];
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id;
  if v_r.id is null then
    perform public.client_record_closed();
  end if;
  v_path := public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                        case when v_r.category = 'sensitive' then v_r.author_member_id end);
  with latest as (
    select distinct on (n.note_id) n.* from public.client_record_note_revisions n
     where n.record_id = v_r.id order by n.note_id, n.revision desc)
  select coalesce(jsonb_agg(jsonb_build_object('note_id', l.note_id, 'revision', l.revision, 'category', l.category,
                                               'body', l.body, 'author_member_id', l.author_member_id,
                                               'written_by_member_id', l.written_by_member_id, 'written_at', l.written_at)
                            order by l.written_at, l.note_id), '[]'::jsonb),
         coalesce(array_agg(l.id), '{}')
    into v_notes, v_ids
    from latest l
   where public.client_record_access(p_workspace_id, v_r.member_id, l.category, l.author_member_id) is not null
     -- a record out of the reader's reach still shows them the notes they wrote
     and (v_path is not null or l.author_member_id = v_me);
  if v_path is null and cardinality(v_ids) = 0 then
    perform public.client_record_closed();
  end if;
  insert into public.client_record_reads (workspace_id, member_id, record_id, read_kind, reader_member_id, reach, revision_ids)
  values (p_workspace_id, v_r.member_id, v_r.id, 'record', v_me, coalesce(v_path, 'author'), v_ids);
  return jsonb_build_object('id', v_r.id, 'member_id', v_r.member_id, 'purpose', v_r.purpose, 'category', v_r.category,
                            'state', v_r.state, 'revision', v_r.revision, 'review_needed', v_r.retention_policy_id is null,
                            'notes', v_notes);
end;
$fn$;
revoke execute on function public.client_record_read_v1(uuid, uuid) from public, anon;
grant execute on function public.client_record_read_v1(uuid, uuid) to authenticated;

-- The records of one customer the reader may open: no note, and a sensitive one only where its notes are open to them.
create or replace function public.client_records_of_v1(p_workspace_id uuid, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_path text := public.client_record_access(p_workspace_id, p_member_id, 'operational', null);
  v_list jsonb;
begin
  if v_path is null then
    perform public.client_record_closed();
  end if;
  -- the administrator, who keeps the records and their holds, also sees which are held
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'purpose', r.purpose, 'category', r.category, 'state', r.state,
                                               'revision', r.revision, 'review_needed', r.retention_policy_id is null,
                                               'created_at', r.created_at)
                            || case when v_path = 'administrator'
                                    then jsonb_build_object('held', public.client_record_held(p_workspace_id, r.id))
                                    else '{}'::jsonb end
                            order by r.created_at, r.id), '[]'::jsonb)
    into v_list
    from public.client_records r
   where r.workspace_id = p_workspace_id and r.member_id = p_member_id
     and (r.category = 'operational'
          or public.client_record_access(p_workspace_id, p_member_id, r.category, r.author_member_id) is not null);
  insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
  values (p_workspace_id, p_member_id, 'records', public.client_record_reader(p_workspace_id), v_path);
  return v_list;
end;
$fn$;
revoke execute on function public.client_records_of_v1(uuid, uuid) from public, anon;
grant execute on function public.client_records_of_v1(uuid, uuid) to authenticated;

-- A customer's consents, every version: for the customer themselves, whoever records consents, and whoever reaches the
-- customer's record.
create or replace function public.client_consents_of_v1(p_workspace_id uuid, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_path text;
  v_list jsonb;
begin
  if public.mcp_is_delegated() or v_me is null or not public.feature_effective(p_workspace_id, 'clientRecords')
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  v_path := case when v_me = p_member_id then 'subject'
                 when public.has_permission(p_workspace_id, 'recordClientConsent') then 'consent_staff'
                 else public.client_record_access(p_workspace_id, p_member_id, 'operational', null) end;
  if v_path is null then
    perform public.client_record_closed();
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'purpose', c.purpose, 'document_version', c.document_version,
                                               'version', c.version, 'decision', c.decision, 'source', c.source,
                                               'evidence', c.evidence, 'effective_at', c.effective_at,
                                               'recorded_by_member_id', c.recorded_by_member_id)
                            order by c.purpose, c.version), '[]'::jsonb)
    into v_list
    from public.client_record_consents c where c.workspace_id = p_workspace_id and c.member_id = p_member_id;
  insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach)
  values (p_workspace_id, p_member_id, 'consents', v_me, v_path);
  return v_list;
end;
$fn$;
revoke execute on function public.client_consents_of_v1(uuid, uuid) from public, anon;
grant execute on function public.client_consents_of_v1(uuid, uuid) to authenticated;

-- Whether the customer's latest decision for [p_purpose] gives exactly [p_document_version]: what an activity that
-- depends on a consent asks before it acts. A withdrawal, a refusal or another version answers false.
create or replace function public.client_consent_given(
  p_workspace_id uuid, p_member_id uuid, p_purpose text, p_document_version text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select c.decision = 'given' and c.document_version = btrim(p_document_version)
                     from public.client_record_consents c
                    where c.workspace_id = p_workspace_id and c.member_id = p_member_id and c.purpose = btrim(p_purpose)
                    order by c.version desc limit 1), false)
$fn$;
revoke execute on function public.client_consent_given(uuid, uuid, text, text) from public, anon, authenticated;

-- ── 7. the commands ─────────────────────────────────────────────────────────────────────────────────────────────────
-- the active retention policy of the business for a record of [p_category], or the refusal
create or replace function public.client_record_policy(p_workspace_id uuid, p_policy_id uuid, p_category text)
returns public.retention_policies language plpgsql stable security definer set search_path = public as $fn$
declare
  v_p public.retention_policies;
begin
  if p_policy_id is null then
    if p_category = 'sensitive' then
      raise exception 'a sensitive record is kept under a policy' using errcode = 'DKX06', detail = 'policy_required';
    end if;
    return null;
  end if;
  select * into v_p from public.retention_policies p
   where p.id = p_policy_id and p.workspace_id = p_workspace_id and p.retired_at is null;
  if v_p.id is null or v_p.category <> p_category then
    raise exception 'the policy does not keep records of this kind' using errcode = 'DKX06', detail = 'policy';
  end if;
  return v_p;
end;
$fn$;
revoke execute on function public.client_record_policy(uuid, uuid, text) from public, anon, authenticated;

create or replace function public.client_record_create_v1(
  p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_purpose text, p_category text,
  p_retention_policy_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_member_id, btrim(coalesce(p_purpose, '')), p_category, p_retention_policy_id)::text);
  v_done jsonb;
  v_policy public.retention_policies;
  v_id uuid;
begin
  if p_category is null or p_category not in ('operational', 'sensitive') then
    raise exception 'a record is operational or sensitive' using errcode = 'DKO01', detail = 'category';
  end if;
  if public.client_record_access(p_workspace_id, p_member_id, p_category, null) is null then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_create', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_purpose, ''))) not between 1 and 200 then
    raise exception 'a record names its purpose in 1 to 200 characters' using errcode = 'DKO01', detail = 'purpose';
  end if;
  v_policy := public.client_record_policy(p_workspace_id, p_retention_policy_id, p_category);
  insert into public.client_records (workspace_id, member_id, purpose, category, retention_policy_id,
                                     retention_policy_version, author_member_id)
  values (p_workspace_id, p_member_id, btrim(p_purpose), p_category, v_policy.id, v_policy.version, v_me)
  returning id into v_id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_create', v_digest,
                               jsonb_build_object('id', v_id, 'revision', 1));
end;
$fn$;
revoke execute on function public.client_record_create_v1(uuid, uuid, uuid, text, text, uuid) from public, anon;
grant execute on function public.client_record_create_v1(uuid, uuid, uuid, text, text, uuid) to authenticated;

-- [p_changes] names what changes (purpose, state, retention_policy_id); what it does not name is kept.
create or replace function public.client_record_update_v1(
  p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_expected_revision integer, p_changes jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_record_id, p_expected_revision, p_changes)::text);
  v_done jsonb;
  v_r public.client_records;
  v_policy public.retention_policies;
  v_purpose text;
  v_state text;
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id for update;
  if v_r.id is null or public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                                    case when v_r.category = 'sensitive' then v_r.author_member_id end) is null then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_update', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_changes is null or jsonb_typeof(p_changes) <> 'object' then
    raise exception 'the changes are an object' using errcode = 'DKO01', detail = 'changes';
  end if;
  if v_r.revision <> coalesce(p_expected_revision, -1) then
    raise exception 'the record changed since it was read' using errcode = 'DKO05', detail = 'record_changed';
  end if;
  v_purpose := case when p_changes ? 'purpose' then btrim(coalesce(p_changes ->> 'purpose', '')) else v_r.purpose end;
  v_state := case when p_changes ? 'state' then p_changes ->> 'state' else v_r.state end;
  if char_length(v_purpose) not between 1 and 200 then
    raise exception 'a record names its purpose in 1 to 200 characters' using errcode = 'DKO01', detail = 'purpose';
  end if;
  if v_state is null or v_state not in ('active', 'archived') then
    raise exception 'a record is active or archived' using errcode = 'DKO01', detail = 'state';
  end if;
  if p_changes ? 'retention_policy_id' then
    v_policy := public.client_record_policy(p_workspace_id, nullif(p_changes ->> 'retention_policy_id', '')::uuid, v_r.category);
  else
    select * into v_policy from public.retention_policies p where p.id = v_r.retention_policy_id;
  end if;
  update public.client_records
     set purpose = v_purpose, state = v_state, retention_policy_id = v_policy.id,
         retention_policy_version = case when v_policy.id is distinct from v_r.retention_policy_id then v_policy.version
                                         else v_r.retention_policy_version end,
         revision = v_r.revision + 1
   where id = v_r.id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_update', v_digest,
                               jsonb_build_object('id', v_r.id, 'revision', v_r.revision + 1));
end;
$fn$;
revoke execute on function public.client_record_update_v1(uuid, uuid, uuid, integer, jsonb) from public, anon;
grant execute on function public.client_record_update_v1(uuid, uuid, uuid, integer, jsonb) to authenticated;

-- A note written: a new note ([p_expected_revision] 0, [p_note_id] drawn by the app) or a revision of the note read at
-- [p_expected_revision]. The note keeps its category and its author; a sensitive note lives in a sensitive record.
create or replace function public.client_record_note_write_v1(
  p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_note_id uuid, p_expected_revision integer,
  p_category text, p_body text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_record_id, p_note_id, p_expected_revision, p_category, p_body)::text);
  v_done jsonb;
  v_r public.client_records;
  v_last public.client_record_note_revisions;
  v_revision integer;
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id;
  if v_r.id is not null and p_note_id is not null then
    select * into v_last from public.client_record_note_revisions n
     where n.note_id = p_note_id order by n.revision desc limit 1;
  end if;
  -- the record itself at its own category (a sensitive record: the administrator, an assignment or the record's
  -- author), then at the note's category; an operational note in a sensitive record is written only by whoever reaches
  -- the sensitive record. A correction also needs the note's own reach.
  if v_r.id is null or p_note_id is null or (v_last.id is not null and v_last.record_id <> v_r.id)
     or p_category is null or p_category not in ('operational', 'sensitive')
     or public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                    case when v_r.category = 'sensitive' then v_r.author_member_id end) is null
     or public.client_record_access(p_workspace_id, v_r.member_id, p_category,
                                    case when p_category = 'sensitive' then v_r.author_member_id end) is null
     or (v_last.id is not null
         and public.client_record_access(p_workspace_id, v_r.member_id, v_last.category, v_last.author_member_id) is null) then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_note_write', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if v_r.state <> 'active' then
    raise exception 'an archived record takes no note' using errcode = 'DKO01', detail = 'record_archived';
  end if;
  if p_category is null or p_category not in ('operational', 'sensitive')
     or (v_last.id is not null and p_category <> v_last.category) then
    raise exception 'a note keeps the category it was written in' using errcode = 'DKO01', detail = 'category';
  end if;
  if p_category = 'sensitive' and v_r.category <> 'sensitive' then
    raise exception 'a sensitive note is kept in a sensitive record, under its policy' using errcode = 'DKX06',
      detail = 'policy_required';
  end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 1 and 20000 then
    raise exception 'a note says something, in at most 20000 characters' using errcode = 'DKO01', detail = 'body';
  end if;
  if coalesce(v_last.revision, 0) <> coalesce(p_expected_revision, -1) then
    raise exception 'the note changed since it was read' using errcode = 'DKO05', detail = 'note_changed';
  end if;
  v_revision := coalesce(v_last.revision, 0) + 1;
  begin
    insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body,
                                                     corrects_revision, author_member_id, written_by_member_id)
    values (p_workspace_id, v_r.id, v_r.member_id, p_note_id, v_revision, p_category, p_body, v_last.revision,
            coalesce(v_last.author_member_id, v_me), v_me);
  exception when unique_violation then
    -- another edit from the same revision was written first; it stays, and this one is not
    raise exception 'the note changed since it was read' using errcode = 'DKO05', detail = 'note_changed';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_note_write', v_digest,
                               jsonb_build_object('note_id', p_note_id, 'revision', v_revision));
end;
$fn$;
revoke execute on function public.client_record_note_write_v1(uuid, uuid, uuid, uuid, integer, text, text) from public, anon;
grant execute on function public.client_record_note_write_v1(uuid, uuid, uuid, uuid, integer, text, text) to authenticated;

-- A consent decision: by the customer themselves (source subject), or by whoever records consents, with where the
-- customer gave it (source staff). [p_expected_version] is the latest version read for the purpose (0: none yet).
create or replace function public.client_consent_record_v1(
  p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_purpose text, p_document_version text, p_decision text,
  p_expected_version integer, p_evidence text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_source text;
  v_digest text := md5(jsonb_build_array(p_member_id, btrim(coalesce(p_purpose, '')), btrim(coalesce(p_document_version, '')),
                                         p_decision, p_expected_version, p_evidence)::text);
  v_done jsonb;
  v_last public.client_record_consents;
  v_id uuid;
begin
  if public.mcp_is_delegated() or v_me is null or not public.feature_effective(p_workspace_id, 'clientRecords')
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  if v_me = p_member_id then
    v_source := 'subject';
  else
    perform public.command_actor(p_workspace_id, 'recordClientConsent', 'clientRecords',
                                 'this page is closed to you', 'this page is closed to you');
    v_source := 'staff';
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_consent_record', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_purpose, ''))) not between 1 and 200
     or char_length(btrim(coalesce(p_document_version, ''))) not between 1 and 100 then
    raise exception 'a consent names its purpose and the version of its document' using errcode = 'DKO01',
      detail = 'consent_terms';
  end if;
  if p_decision is null or p_decision not in ('given', 'refused', 'withdrawn') then
    raise exception 'a consent is given, refused or withdrawn' using errcode = 'DKO01', detail = 'decision';
  end if;
  if (v_source = 'staff') <> (char_length(btrim(coalesce(p_evidence, ''))) between 1 and 500) then
    raise exception 'a consent recorded for the customer says where they gave it' using errcode = 'DKO01',
      detail = 'evidence';
  end if;
  select * into v_last from public.client_record_consents c
   where c.workspace_id = p_workspace_id and c.member_id = p_member_id and c.purpose = btrim(p_purpose)
   order by c.version desc limit 1;
  if coalesce(v_last.version, 0) <> coalesce(p_expected_version, -1) then
    raise exception 'the consent changed since it was read' using errcode = 'DKO05', detail = 'consent_changed';
  end if;
  if p_decision = 'withdrawn'
     and (v_last.decision is distinct from 'given' or v_last.document_version <> btrim(p_document_version)) then
    raise exception 'only a consent given is withdrawn' using errcode = 'DKO01', detail = 'nothing_to_withdraw';
  end if;
  begin
    insert into public.client_record_consents (workspace_id, member_id, purpose, document_version, version, decision,
                                               source, evidence, recorded_by_member_id)
    values (p_workspace_id, p_member_id, btrim(p_purpose), btrim(p_document_version), coalesce(v_last.version, 0) + 1,
            p_decision, v_source, case when v_source = 'staff' then btrim(p_evidence) end, v_me)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'the consent changed since it was read' using errcode = 'DKO05', detail = 'consent_changed';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'client_consent_record', v_digest,
                               jsonb_build_object('id', v_id, 'version', coalesce(v_last.version, 0) + 1, 'source', v_source));
end;
$fn$;
revoke execute on function public.client_consent_record_v1(uuid, uuid, uuid, text, text, text, integer, text) from public, anon;
grant execute on function public.client_consent_record_v1(uuid, uuid, uuid, text, text, text, integer, text) to authenticated;

-- The record administrator assigns a practitioner (a member) to a customer, or ends the assignment ([p_ended]).
create or replace function public.client_record_assign_v1(
  p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_assignee_member_id uuid, p_ended boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_member_id, p_assignee_member_id, coalesce(p_ended, false))::text);
  v_done jsonb;
  v_id uuid;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_assign', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id))
     or not exists (select 1 from public.members a where a.workspace_id = p_workspace_id and a.id = p_assignee_member_id
                                                      and a.status = 'active' and a.user_id is not null) then
    raise exception 'an assignment names a customer and an active member of the business' using errcode = 'DKO01',
      detail = 'assignee';
  end if;
  select a.id into v_id from public.client_record_assignments a
   where a.workspace_id = p_workspace_id and a.member_id = p_member_id and a.assignee_member_id = p_assignee_member_id
     and a.ended_at is null for update;
  if coalesce(p_ended, false) then
    update public.client_record_assignments set ended_at = now(), ended_by_member_id = v_me where id = v_id;
  elsif v_id is null then
    insert into public.client_record_assignments (workspace_id, member_id, assignee_member_id, assigned_by_member_id)
    values (p_workspace_id, p_member_id, p_assignee_member_id, v_me) returning id into v_id;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_assign', v_digest,
                               jsonb_build_object('id', v_id, 'ended', coalesce(p_ended, false)));
end;
$fn$;
revoke execute on function public.client_record_assign_v1(uuid, uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.client_record_assign_v1(uuid, uuid, uuid, uuid, boolean) to authenticated;

-- The record administrator sets how a policy keeps client records: [p_terms] names what changes (category,
-- clock_start, end_action, effective_from); the policy read at [p_expected_version], whose version then rises.
create or replace function public.retention_policy_terms_v1(
  p_workspace_id uuid, p_request_id uuid, p_policy_id uuid, p_expected_version integer, p_terms jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to administer the record policy', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_policy_id, p_expected_version, p_terms)::text);
  v_done jsonb;
  v_p public.retention_policies;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_terms', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then
    raise exception 'the terms are an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  select * into v_p from public.retention_policies p
   where p.id = p_policy_id and p.workspace_id = p_workspace_id for update;
  if v_p.id is null then
    raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
  end if;
  if v_p.version <> coalesce(p_expected_version, -1) then
    raise exception 'the policy changed since it was read' using errcode = 'DKO05', detail = 'policy_changed';
  end if;
  v_p.category := coalesce(p_terms ->> 'category', v_p.category);
  v_p.clock_start := coalesce(p_terms ->> 'clock_start', v_p.clock_start);
  v_p.end_action := coalesce(p_terms ->> 'end_action', v_p.end_action);
  if p_terms ? 'effective_from' then
    v_p.effective_from := (p_terms ->> 'effective_from')::date;
  end if;
  if v_p.category not in ('operational', 'sensitive') or v_p.clock_start not in ('last_contact', 'record_date')
     or v_p.end_action not in ('anonymise', 'erase', 'archive') then
    raise exception 'not a term of a retention policy' using errcode = 'DKX06', detail = 'terms';
  end if;
  if exists (select 1 from public.client_records r where r.retention_policy_id = v_p.id and r.category <> v_p.category) then
    raise exception 'the policy keeps records of another kind' using errcode = 'DKX06', detail = 'policy_in_use';
  end if;
  update public.retention_policies
     set category = v_p.category, clock_start = v_p.clock_start, end_action = v_p.end_action,
         effective_from = v_p.effective_from
   where id = v_p.id
  returning * into v_p;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_terms', v_digest,
                               jsonb_build_object('id', v_p.id, 'version', v_p.version));
end;
$fn$;
revoke execute on function public.retention_policy_terms_v1(uuid, uuid, uuid, integer, jsonb) from public, anon;
grant execute on function public.retention_policy_terms_v1(uuid, uuid, uuid, integer, jsonb) to authenticated;

-- A hold on the client records: on one record ([p_record_id]) or on every record of the business (null). Only the record
-- administrator places it.
create or replace function public.client_record_hold_place_v1(
  p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to hold the client records', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_record_id, btrim(coalesce(p_reason, '')))::text);
  v_done jsonb;
  v_id uuid;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_hold_place', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_record_id is not null
     and not exists (select 1 from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id) then
    raise exception 'not a client record of the business' using errcode = 'DKX07', detail = 'hold_record';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold names its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  if exists (select 1 from public.client_record_holds h
              where h.workspace_id = p_workspace_id and h.released_at is null
                and h.record_id is not distinct from p_record_id) then
    raise exception 'this hold is already in place' using errcode = 'DKX07', detail = 'hold_in_place';
  end if;
  insert into public.client_record_holds (workspace_id, record_id, reason, placed_by_member_id)
  values (p_workspace_id, p_record_id, btrim(p_reason), v_me)
  returning id into v_id;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_hold_place', v_digest,
                               jsonb_build_object('id', v_id));
end;
$fn$;
revoke execute on function public.client_record_hold_place_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.client_record_hold_place_v1(uuid, uuid, uuid, text) to authenticated;

-- The record administrator releases a hold in place, with the reason.
create or replace function public.client_record_hold_release_v1(
  p_workspace_id uuid, p_request_id uuid, p_hold_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'not allowed to hold the client records', 'the client records are off');
  v_digest text := md5(jsonb_build_array(p_hold_id, btrim(coalesce(p_reason, '')))::text);
  v_done jsonb;
begin
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_hold_release', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold is released with its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  update public.client_record_holds
     set released_at = now(), released_by_member_id = v_me, release_reason = btrim(p_reason)
   where id = p_hold_id and workspace_id = p_workspace_id and released_at is null;
  if not found then
    raise exception 'no such hold in place' using errcode = 'DKX07', detail = 'hold_unknown';
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_hold_release', v_digest,
                               jsonb_build_object('id', p_hold_id));
end;
$fn$;
revoke execute on function public.client_record_hold_release_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.client_record_hold_release_v1(uuid, uuid, uuid, text) to authenticated;

-- ── the workbook: the holds, whole, for whoever exports and administers the client records ───────────────────────────
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('client_record_holds', 'administerClientRecords');
-- END EXPORT TABLE ROWS

-- the builtin association template names every feature, clientRecords among them (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- ── 8. the setup step and the level ─────────────────────────────────────────────────────────────────────────────────
-- restates 1113
create or replace function public.setup_step_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json$[{"id":"basics","group":"open","milestone":"bookable","route":"/setup/step/basics","evidence":"basics","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"hours","group":"open","milestone":"bookable","route":"/setup/step/hours","evidence":"hours","feature":null,"required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"places","group":"open","milestone":"bookable","route":"/setup/step/places","evidence":"places","feature":"placeBooking","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"member_rights","group":"open","milestone":"bookable","route":"/setup/step/member_rights","evidence":"member_rights","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":1,"secret":false},{"id":"invite","group":"open","milestone":"bookable","route":"/setup/step/invite","evidence":"invite","feature":null,"required":false,"depends_on":["member_rights"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"pricing","group":"run","milestone":"money","route":"/setup/step/pricing","evidence":"pricing","feature":"moneyTab","also_needs":"placeBooking","required":true,"depends_on":[],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"services","group":"run","milestone":"money","route":"/setup/step/services","evidence":"services","feature":"services","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_services","group":"run","milestone":"bookable","route":"/services","evidence":"session_services","feature":"sessions","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_practitioners","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"session_practitioners","feature":"sessions","required":true,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rooms","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"session_rooms","feature":"sessions","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"session_timetable","group":"run","milestone":"bookable","route":"/sessions/timetable","evidence":"session_timetable","feature":"sessions","required":true,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"session_passes","group":"run","milestone":"money","route":"/sessions/products","evidence":"session_passes","feature":"sessionPasses","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rules","group":"run","milestone":"bookable","route":"/services","evidence":"manual","feature":"sessions","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_roles","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"shared_roles","feature":"sessions","required":false,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_room","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"shared_room","feature":"sessions","also_needs":"placeBooking","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"space_rental","group":"run","milestone":"money","route":"/money/space-rental","evidence":"space_rental","feature":"spaceRental","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"payment_methods","group":"run","milestone":"money","route":"/setup/step/payment_methods","evidence":"payment_methods","feature":"moneyTab","required":true,"depends_on":["pricing"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"online_payments","group":"run","milestone":"money","route":"/setup/step/online_payments","evidence":"online_payments","feature":"onlinePayments","required":true,"depends_on":["payment_methods"],"actor":"operator","estimate_minutes":5,"secret":true},{"id":"approvals","group":"run","milestone":"money","route":"/setup/step/approvals","evidence":"approvals","feature":null,"required":true,"depends_on":["invite"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"new_members","group":"run","milestone":"live","route":"/setup/step/new_members","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"notifications","group":"run","milestone":"live","route":"/setup/step/notifications","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"limits","group":"run","milestone":"live","route":"/setup/step/limits","evidence":"manual","feature":"bookingPolicies","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"kiosk","group":"run","milestone":"live","route":"/setup/step/kiosk","evidence":"kiosk","feature":"kioskMode","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"purchases","group":"run","milestone":"money","route":"/setup/step/purchases","evidence":"purchases","feature":"purchases","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"lease","group":"run","milestone":"money","route":"/setup/step/lease","evidence":"lease","feature":"premisesLease","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"assets","group":"run","milestone":"money","route":"/setup/step/assets","evidence":"assets","feature":"assetRegister","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"look","group":"run","milestone":"live","route":"/setup/step/look","evidence":"look","feature":"workspaceBranding","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"public_page","group":"run","milestone":"live","route":"/setup/step/public_page","evidence":"public_page","feature":"publicListings","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"client_records","group":"run","milestone":"live","route":"/setup/step/client_records","evidence":"manual","feature":"clientRecords","required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"legal_identity","group":"grow","milestone":"invoice","route":"/setup/step/legal_identity","evidence":"legal_identity","feature":"invoicing","required":true,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"vat","group":"grow","milestone":"invoice","route":"/setup/step/vat","evidence":"vat","feature":"vatManagement","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"numbering","group":"grow","milestone":"invoice","route":"/setup/step/numbering","evidence":"numbering","feature":"numberSequences","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"documents","group":"grow","milestone":"invoice","route":"/setup/step/documents","evidence":"documents","feature":"invoicePdfTemplate","required":false,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"einvoicing","group":"grow","milestone":"invoice","route":"/setup/step/einvoicing","evidence":"einvoicing","feature":"einvoiceCustomerDelivery","required":true,"depends_on":["legal_identity","numbering"],"actor":"owner","estimate_minutes":15,"secret":true},{"id":"accounting","group":"grow","milestone":"invoice","route":"/setup/step/accounting","evidence":"accounting","feature":"accountingBook","required":true,"depends_on":["vat"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"reminders","group":"grow","milestone":"invoice","route":"/setup/step/reminders","evidence":"reminders","feature":"dunning","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"first_booking","group":"launch","milestone":"live","route":"/reserve","evidence":"first_booking","feature":"placeBooking","required":true,"depends_on":["places","member_rights"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"recovery","group":"launch","milestone":"live","route":"/workspace-settings","evidence":"recovery","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"assistant","group":"launch","milestone":"live","route":"/settings/assistant-setup","evidence":"assistant","feature":"mcpAccess","required":false,"depends_on":[],"actor":"operator","estimate_minutes":5,"secret":false}]$json$::jsonb;
$fn$;
revoke execute on function public.setup_step_catalogue() from public, anon;
grant execute on function public.setup_step_catalogue() to authenticated;

-- restates 1176
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- the assistant may mark the client records step as anyone may (dart run tool/build_mcp_contract.dart)
-- restates 1196
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;

-- ── 9. a person's own export: their client records, notes, consents, assignments and who read them ──────────────────
-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('client_records', 'client_records', 'member_id', 'member'),
('client_record_notes', 'client_record_note_revisions', 'member_id', 'member'),
('client_record_consents', 'client_record_consents', 'member_id', 'member'),
('client_record_assignments', 'client_record_assignments', 'member_id', 'member'),
('client_record_reads', 'client_record_reads', 'member_id', 'member');
-- END PERSONAL EXPORT ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1197);
