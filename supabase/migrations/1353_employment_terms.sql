-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two rights and one feature that is off; two new tables; three commands and a reader; five functions patched or restated, one trigger.
--  An app of the last release sets and reads the employment switch as before; it is refused only where the switch would undo
--  terms with a date or an amount, which that app cannot show)
--
-- Since when somebody is employed, on what monthly terms and to which bank account. Nothing is paid or booked from here.
--
--   * employment_terms: append-only. A member has one line of revisions, numbered from 1. Each states one of their terms as
--     it is from then on, or takes it back (withdrawn); the last revision of a term counts, and terms never overlap. From is
--     included, until is not. The business's own day decides what is in force. An amount that is not given is null, never 0.
--   * employee_bank_revisions: append-only, with the outcome of supplier_iban_check beside each, as a supplier's are kept.
--     It is typed here for this person and never taken from a supplier.
--   * employment_term_save_v1 adds a term or corrects one. A new term ends the open one before it on the day it begins.
--     employment_end_v1 ends the employment on a day and takes back what would begin on it or later.
--     employee_bank_save_v1 states the account, or with three empty texts that there is none any more.
--     Each names the revision it follows, and is refused when another was written since.
--   * Who reads (employment_terms_v1): the person their own terms and account; viewPay the terms of all; managePay the terms
--     and the accounts of all, because who writes a revision has read the one before it. An owner or co-owner whose role
--     holds neither right still sees the switch today: they are told whether an account is given, and nothing else.
--     A paused or departed person is no reader; their own terms and account stay readable to the two rights.
--   * The switch: an old true is a term with an unknown start and no amount, an old false is no term. The switch adds such a
--     term and takes it back; it never ends or replaces one that has a date or an amount.
--   * With employees on, an engagement of the kind employee needs terms in force on its first day, or today without one.
--   * Erasing a membership deletes the bank account and what was sent to state it. The terms stay, as the switch does and
--     as the business's books do: they are its record of what was agreed.
-- Refusals: DKN01 the page is closed (no right, feature off, an assistant, no such person), always in the same words;
-- DKO05 employment_changed, account_changed: another revision was written since; DKO01 with a detail: employment_dates,
-- employment_overlap, employment_amount, employment_details, employment_term_unknown, employment_nothing_to_end,
-- account_details, account_erased, employment_page, employee_without_terms, history_kept; DKG07, DKG31 a request id used
-- for something else or by someone else.
--
-- Locks are taken in one order: the request, then the member's row, which every writer of terms and accounts passes.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. the feature and the rights ───────────────────────────────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('employees', null, false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- restates 1349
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
    'bookOwnAppointments', 'reserveRooms', 'auditClientRecords', 'viewPay', 'managePay'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- the catalogue holds viewPay now, so a co-owner's default no longer names it apart; an administrator's names neither right
do $roles$
declare
  v_def text := pg_temp.anchor_replace(pg_get_functiondef('public.role_default_permissions(text)'::regprocedure),
    $a$public.role_permission_catalog() || array['viewPay']$a$, 'public.role_permission_catalog()');
begin
  if v_def is null then
    raise exception 'role_default_permissions is not as expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$roles$;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay"],"process":"workspaceAccess"}'),
('workspace.feature_flags.employees', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"workspaceAccess"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments","reserveRooms","auditClientRecords","viewPay","managePay"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── 2. the records ──────────────────────────────────────────────────────────────────────────────────────────────────
create table public.employment_terms (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  -- one line per member: a writer names the last number they read
  revision integer not null check (revision >= 1),
  -- the term this revision states; its last revision counts
  term_id uuid not null,
  state text not null default 'stated' check (state in ('stated', 'withdrawn')),
  -- null: employed, but nobody stated since when
  valid_from date,
  -- the first day the term no longer holds; null: open
  valid_until date,
  -- what the outside pay office calls the monthly amount, in minor units; null: not given
  monthly_amount_minor bigint check (monthly_amount_minor >= 0),
  currency_code text check (currency_code ~ '^[A-Z]{3}$'),
  pay_basis text not null default '' check (char_length(pay_basis) <= 200),
  due_day integer check (due_day between 1 and 31),
  employee_number text not null default '' check (char_length(employee_number) <= 60),
  -- a command, the switch, or the switch as it stood when this table was made
  cause text not null check (cause in ('command', 'switch', 'carried_over')),
  -- the member who wrote it, by id only, so that their leaving changes no revision; null: carried over
  changed_by uuid,
  changed_at timestamptz not null default now(),
  unique (member_id, revision),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  constraint employment_terms_dates check (valid_until > valid_from),
  constraint employment_terms_amount check ((monthly_amount_minor is null) = (currency_code is null))
);
select public.ensure_system_columns('employment_terms');
create index employment_terms_member on public.employment_terms (workspace_id, member_id, term_id, revision desc);

create table public.employee_bank_revisions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  revision integer not null check (revision >= 1),
  account_holder text not null default '' check (char_length(account_holder) <= 200),
  iban text not null default '' check (char_length(iban) <= 40),
  bic text not null default '' check (char_length(bic) <= 20),
  validation text not null check (validation in ('valid', 'invalid', 'cleared')),
  validation_detail text not null default '' check (char_length(validation_detail) <= 200),
  changed_by uuid not null,
  changed_at timestamptz not null default now(),
  unique (member_id, revision),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('employee_bank_revisions');
create index employee_bank_revisions_member on public.employee_bank_revisions (workspace_id, member_id);

-- Nobody reads or writes either table directly. The read policies name the right, for the policy manifest; the grants are
-- taken back.
select public.ensure_table_guards('public.employment_terms', array['viewPay', 'managePay']);
select public.ensure_table_guards('public.employee_bank_revisions', array['managePay']);
revoke all on public.employment_terms, public.employee_bank_revisions from anon, authenticated;

-- a customer without an account is nobody's employee
create trigger customer_subject_refused before insert or update of member_id on public.employment_terms
  for each row execute function public.reject_customer_subject('member_id');
create trigger customer_subject_refused before insert or update of member_id on public.employee_bank_revisions
  for each row execute function public.reject_customer_subject('member_id');

-- A revision is never changed, and goes only with its business or its member's row. The one exception is the bank account of
-- somebody who erases their membership, named in the setting deskilo.employee_bank_erase.
create function public.employment_history_kept()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and (pg_trigger_depth() > 1
      or (tg_table_name = 'employee_bank_revisions'
          and coalesce(current_setting('deskilo.employee_bank_erase', true), '') = old.member_id::text)) then
    return old;
  end if;
  raise exception 'an employment keeps its history' using errcode = 'DKO01', detail = 'history_kept';
end;
$fn$;
revoke execute on function public.employment_history_kept() from public, anon, authenticated;
create trigger employment_terms_kept before update or delete on public.employment_terms
  for each row execute function public.employment_history_kept();
create trigger employee_bank_revisions_kept before update or delete on public.employee_bank_revisions
  for each row execute function public.employment_history_kept();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('employment_terms', 'managePay'),
('employee_bank_revisions', 'managePay');
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('employment_terms', 'employment_terms', 'member_id', 'member_in_workspace'),
('employee_bank_revisions', 'employee_bank_revisions', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- ── 3. what the server asks itself ──────────────────────────────────────────────────────────────────────────────────

-- The terms of a member as they count now: the last revision of each, without those taken back.
create function public.employment_current(p_member uuid)
returns setof public.employment_terms language sql stable security definer set search_path = public as $fn$
  select * from (select distinct on (t.term_id) t.* from public.employment_terms t
                  where t.member_id = p_member order by t.term_id, t.revision desc) x
   where x.state = 'stated'
$fn$;
revoke execute on function public.employment_current(uuid) from public, anon, authenticated;

-- Whether a member is employed on a day of the business's calendar.
create function public.employment_on(p_member uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.employment_current(p_member) t where daterange(t.valid_from, t.valid_until, '[)') @> p_day)
$fn$;
revoke execute on function public.employment_on(uuid, date) from public, anon, authenticated;

-- The number of the last revision of a member's terms, 0 before the first.
create function public.employment_revision(p_member uuid)
returns integer language sql stable security definer set search_path = public as $fn$
  select coalesce(max(t.revision), 0) from public.employment_terms t where t.member_id = p_member
$fn$;
revoke execute on function public.employment_revision(uuid) from public, anon, authenticated;

-- The refusal of whoever may not come here. The same words whatever the reason, so that they tell nothing of the person.
create function public.employment_closed()
returns void language plpgsql immutable set search_path = public as $fn$
begin
  raise exception 'this page is closed to you' using errcode = 'DKN01';
end;
$fn$;
revoke execute on function public.employment_closed() from public, anon, authenticated;

-- Whoever writes pay, asked before and again after the member's row is locked: a right taken away while waiting is gone. The
-- person is a member of this business, also a paused or departed one, whose last terms are still corrected.
create function public.employment_writer(p_workspace_id uuid, p_member uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'managePay', 'employees', 'this page is closed to you', 'this page is closed to you');
begin
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.id = p_member and m.status <> 'customer') then
    perform public.employment_closed();
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.employment_writer(uuid, uuid) from public, anon, authenticated;

-- Writes the next revision of a member's terms from [p_term], under the lock of the member's row. Every writer ends here, so
-- that no two terms of one member overlap.
create function public.employment_write(p_term public.employment_terms)
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_revision integer := public.employment_revision(p_term.member_id) + 1;
begin
  if p_term.state = 'stated' and exists (
       select 1 from public.employment_current(p_term.member_id) t
        where t.term_id <> p_term.term_id
          and daterange(t.valid_from, t.valid_until, '[)') && daterange(p_term.valid_from, p_term.valid_until, '[)')) then
    raise exception 'these terms overlap others of the same person' using errcode = 'DKO01', detail = 'employment_overlap';
  end if;
  insert into public.employment_terms (workspace_id, member_id, revision, term_id, state, valid_from, valid_until,
                                       monthly_amount_minor, currency_code, pay_basis, due_day, employee_number, cause, changed_by)
  values (p_term.workspace_id, p_term.member_id, v_revision, p_term.term_id, p_term.state, p_term.valid_from, p_term.valid_until,
          p_term.monthly_amount_minor, p_term.currency_code, p_term.pay_basis, p_term.due_day, p_term.employee_number,
          p_term.cause, p_term.changed_by);
  return v_revision;
end;
$fn$;
revoke execute on function public.employment_write(public.employment_terms) from public, anon, authenticated;

-- ── 4. the commands ─────────────────────────────────────────────────────────────────────────────────────────────────

-- Adds a term, or corrects the one [p_term_id] names, after the revision [p_follows] (0 before the first). The answer names
-- the revision and the term and carries no amount: a request is kept, and the reader is asked for the rest.
create function public.employment_term_save_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer,
  p_term_id uuid, p_valid_from date, p_valid_until date default null, p_monthly_amount_minor bigint default null,
  p_currency_code text default null, p_pay_basis text default null, p_due_day integer default null,
  p_employee_number text default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, p_term_id, p_valid_from, p_valid_until, p_monthly_amount_minor,
                                         p_currency_code, p_pay_basis, p_due_day, p_employee_number)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employment_term_save', v_digest);
  v_before public.employment_terms;
  v_open public.employment_terms;
  t public.employment_terms;
  v_revision integer;
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  v_revision := public.employment_revision(p_member_id);
  if p_follows is distinct from v_revision then
    raise exception 'the employment changed since it was read' using errcode = 'DKO05', detail = 'employment_changed';
  end if;
  if p_term_id is not null then
    select * into v_before from public.employment_current(p_member_id) c where c.term_id = p_term_id;
    if v_before.id is null then
      raise exception 'no such terms of this person' using errcode = 'DKO01', detail = 'employment_term_unknown';
    end if;
  end if;
  -- a start stays unknown only where it was: whoever adds a term says from when
  if (p_valid_from is null and (p_term_id is null or v_before.valid_from is not null)) or p_valid_until <= p_valid_from then
    raise exception 'terms have a first day, and end after it' using errcode = 'DKO01', detail = 'employment_dates';
  end if;
  t.monthly_amount_minor := p_monthly_amount_minor;
  if p_monthly_amount_minor is not null then
    select upper(coalesce(nullif(btrim(p_currency_code), ''), w.currency_code)) into t.currency_code
      from public.workspaces w where w.id = p_workspace_id;
    if p_monthly_amount_minor < 0 or t.currency_code is null or t.currency_code !~ '^[A-Z]{3}$' then
      raise exception 'an amount is zero or more, in a currency' using errcode = 'DKO01', detail = 'employment_amount';
    end if;
  end if;
  t.pay_basis := btrim(coalesce(p_pay_basis, ''));
  t.employee_number := btrim(coalesce(p_employee_number, ''));
  t.due_day := p_due_day;
  if char_length(t.pay_basis) > 200 or char_length(t.employee_number) > 60 or p_due_day not between 1 and 31 then
    raise exception 'the pay basis, the number or the due day does not fit' using errcode = 'DKO01', detail = 'employment_details';
  end if;
  t.workspace_id := p_workspace_id;
  t.member_id := p_member_id;
  t.term_id := coalesce(p_term_id, gen_random_uuid());
  t.state := 'stated';
  t.valid_from := p_valid_from;
  t.valid_until := p_valid_until;
  t.cause := 'command';
  t.changed_by := v_me;
  -- the same terms again are no new revision
  if p_term_id is null
     or (v_before.valid_from, v_before.valid_until, v_before.monthly_amount_minor, v_before.currency_code, v_before.pay_basis,
         v_before.due_day, v_before.employee_number)
        is distinct from (t.valid_from, t.valid_until, t.monthly_amount_minor, t.currency_code, t.pay_basis, t.due_day,
                          t.employee_number) then
    -- a raise from next month is one act: the open term before it ends on the day the new one begins. Its author read it, by
    -- the revision they name. A term with an end is never moved
    if p_term_id is null then
      select * into v_open from public.employment_current(p_member_id) c
       where c.valid_until is null and (c.valid_from is null or c.valid_from < p_valid_from);
      if v_open.id is not null then
        v_open.valid_until := p_valid_from;
        v_open.cause := 'command';
        v_open.changed_by := v_me;
        perform public.employment_write(v_open);
      end if;
    end if;
    v_revision := public.employment_write(t);
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employment_term_save', v_digest,
    jsonb_build_object('member_id', p_member_id, 'term_id', t.term_id, 'revision', v_revision));
end;
$fn$;
revoke execute on function public.employment_term_save_v1(uuid, uuid, uuid, integer, uuid, date, date, bigint, text, text, integer, text) from public, anon;
grant execute on function public.employment_term_save_v1(uuid, uuid, uuid, integer, uuid, date, date, bigint, text, text, integer, text) to authenticated;

-- Ends the employment: [p_until] is the first day the person is no longer employed. The term of that day ends there, and one
-- that would begin on it or later is taken back, or the person would be employed again.
create function public.employment_end_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer, p_until date)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, p_until)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employment_end', v_digest);
  t public.employment_terms;
  v_revision integer;
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  v_revision := public.employment_revision(p_member_id);
  if p_follows is distinct from v_revision then
    raise exception 'the employment changed since it was read' using errcode = 'DKO05', detail = 'employment_changed';
  end if;
  if p_until is null then
    raise exception 'an employment ends on a day' using errcode = 'DKO01', detail = 'employment_dates';
  end if;
  for t in select * from public.employment_current(p_member_id) c
            where c.valid_until is null or c.valid_until > p_until
            order by c.valid_from nulls first loop
    if t.valid_from >= p_until then
      t.state := 'withdrawn';
    else
      t.valid_until := p_until;
    end if;
    t.cause := 'command';
    t.changed_by := v_me;
    v_revision := public.employment_write(t);
  end loop;
  if v_revision = p_follows then
    raise exception 'no terms of this person last until that day' using errcode = 'DKO01', detail = 'employment_nothing_to_end';
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employment_end', v_digest,
    jsonb_build_object('member_id', p_member_id, 'revision', v_revision));
end;
$fn$;
revoke execute on function public.employment_end_v1(uuid, uuid, uuid, integer, date) from public, anon;
grant execute on function public.employment_end_v1(uuid, uuid, uuid, integer, date) to authenticated;

-- States a person's bank account after the revision [p_follows], with what the check says of it: one that does not pass is
-- kept and marked, as a supplier's is. Three empty texts say that there is none any more.
create function public.employee_bank_save_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer,
  p_account_holder text, p_iban text, p_bic text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_holder text := btrim(coalesce(p_account_holder, ''));
  v_iban text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  v_bic text := upper(regexp_replace(coalesce(p_bic, ''), '\s', '', 'g'));
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, v_holder, v_iban, v_bic)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employee_bank_save', v_digest);
  v_check text := public.supplier_iban_check(v_iban);
  v_last public.employee_bank_revisions;
  v_validation text := 'invalid';
  v_detail text := '';
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  -- in a statement after the lock, which sees the erasure it waited for
  if exists (select 1 from public.members m join public.client_record_disposals d on d.workspace_id = m.workspace_id and d.member_id = m.id
              where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status = 'exited'
                and d.record_id is null and d.cause = 'membership_erasure') then
    raise exception 'this person erased their membership' using errcode = 'DKO01', detail = 'account_erased';
  end if;
  select * into v_last from public.employee_bank_revisions b where b.member_id = p_member_id order by b.revision desc limit 1;
  if p_follows is distinct from coalesce(v_last.revision, 0) then
    raise exception 'the bank account changed since it was read' using errcode = 'DKO05', detail = 'account_changed';
  end if;
  if char_length(v_holder) > 200 or char_length(v_iban) > 40 or char_length(v_bic) > 20 then
    raise exception 'the holder, the IBAN or the BIC is too long' using errcode = 'DKO01', detail = 'account_details';
  end if;
  if v_holder = '' and v_iban = '' and v_bic = '' then
    v_validation := 'cleared';
  elsif v_check <> 'valid' then
    v_detail := 'iban_' || v_check;
  elsif v_bic <> '' and v_bic !~ '^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$' then
    v_detail := 'bic_format';
  else
    v_validation := 'valid';
  end if;
  -- the same account again, or none where there was none, is no new revision
  if (v_holder, v_iban, v_bic) is distinct from (coalesce(v_last.account_holder, ''), coalesce(v_last.iban, ''), coalesce(v_last.bic, '')) then
    insert into public.employee_bank_revisions (workspace_id, member_id, revision, account_holder, iban, bic, validation,
                                                validation_detail, changed_by)
    values (p_workspace_id, p_member_id, p_follows + 1, v_holder, v_iban, v_bic, v_validation, v_detail, v_me)
    returning * into v_last;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employee_bank_save', v_digest,
    jsonb_build_object('subject_id', p_member_id, 'account_revision', coalesce(v_last.revision, 0),
                       'validation', coalesce(v_last.validation, 'cleared'), 'validation_detail', coalesce(v_last.validation_detail, '')));
end;
$fn$;
revoke execute on function public.employee_bank_save_v1(uuid, uuid, uuid, integer, text, text, text) from public, anon;
grant execute on function public.employee_bank_save_v1(uuid, uuid, uuid, integer, text, text, text) to authenticated;

-- ── 5. the reader ───────────────────────────────────────────────────────────────────────────────────────────────────

-- What is told of one member: always whether an account is given; the terms with [p_terms], the account with [p_account], and
-- of what is told every revision with [p_history]. The caller has asked the rights.
create function public.employment_answer(p_workspace_id uuid, p_member uuid, p_terms boolean, p_account boolean, p_history boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_last public.employee_bank_revisions;
  v jsonb;
begin
  select * into v_last from public.employee_bank_revisions b where b.member_id = p_member order by b.revision desc limit 1;
  v := jsonb_build_object('member_id', p_member, 'account_given', coalesce(v_last.validation <> 'cleared', false));
  if p_terms then
    v := v || jsonb_build_object('revision', public.employment_revision(p_member), 'employed', public.employment_on(p_member, v_today),
      'terms', coalesce((select jsonb_agg(jsonb_build_object('term_id', t.term_id, 'revision', t.revision,
          'valid_from', t.valid_from, 'valid_until', t.valid_until, 'monthly_amount_minor', t.monthly_amount_minor,
          'currency_code', t.currency_code, 'pay_basis', t.pay_basis, 'due_day', t.due_day, 'employee_number', t.employee_number,
          'standing', case when t.valid_from > v_today then 'coming' when t.valid_until <= v_today then 'past' else 'in_force' end)
          order by t.valid_from nulls first) from public.employment_current(p_member) t), '[]'::jsonb));
    if p_history then
      v := v || jsonb_build_object('history', coalesce((select jsonb_agg(jsonb_build_object('term_id', t.term_id, 'revision', t.revision,
          'state', t.state, 'valid_from', t.valid_from, 'valid_until', t.valid_until, 'monthly_amount_minor', t.monthly_amount_minor,
          'currency_code', t.currency_code, 'pay_basis', t.pay_basis, 'due_day', t.due_day, 'employee_number', t.employee_number,
          'cause', t.cause, 'changed_by', t.changed_by, 'changed_at', t.changed_at) order by t.revision desc)
          from public.employment_terms t where t.member_id = p_member), '[]'::jsonb));
    end if;
  end if;
  if p_account then
    v := v || jsonb_build_object('account_revision', coalesce(v_last.revision, 0), 'account', case when v_last.validation <> 'cleared' then
      jsonb_build_object('account_holder', v_last.account_holder, 'iban', v_last.iban, 'bic', v_last.bic,
                         'validation', v_last.validation, 'validation_detail', v_last.validation_detail) end);
    if p_history then
      v := v || jsonb_build_object('account_history', coalesce((select jsonb_agg(jsonb_build_object('revision', b.revision,
          'account_holder', b.account_holder, 'iban', b.iban, 'bic', b.bic, 'validation', b.validation,
          'validation_detail', b.validation_detail, 'changed_by', b.changed_by, 'changed_at', b.changed_at) order by b.revision desc)
          from public.employee_bank_revisions b where b.member_id = p_member), '[]'::jsonb));
    end if;
  end if;
  return v;
end;
$fn$;
revoke execute on function public.employment_answer(uuid, uuid, boolean, boolean, boolean) from public, anon, authenticated;

-- One member's employment with its history, or without [p_member_id] everybody's who has terms or an account, without the
-- history and the accounts. What is told follows the caller's rights, see the head of this file.
create function public.employment_terms_v1(p_workspace_id uuid, p_member_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
  v_account boolean;
  v_terms boolean;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'employees') then
    perform public.employment_closed();
  end if;
  v_account := v_me is not distinct from p_member_id or public.has_permission(p_workspace_id, 'managePay');
  v_terms := v_account or public.has_permission(p_workspace_id, 'viewPay');
  if p_member_id is null then
    if not v_terms then
      perform public.employment_closed();
    end if;
    return jsonb_build_object('today', public.workspace_today(p_workspace_id), 'items', coalesce((
      select jsonb_agg(public.employment_answer(p_workspace_id, x.member_id, true, false, false) order by x.member_id)
        from (select t.member_id from public.employment_terms t where t.workspace_id = p_workspace_id
              union select b.member_id from public.employee_bank_revisions b where b.workspace_id = p_workspace_id) x), '[]'::jsonb));
  end if;
  -- the owner's side sees the switch (member_employment_status) also where its role holds neither right
  if not (v_terms or public.is_owner_of(p_workspace_id))
     or not exists (select 1 from public.members m
                     where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status <> 'customer') then
    perform public.employment_closed();
  end if;
  return jsonb_build_object('today', public.workspace_today(p_workspace_id), 'items', jsonb_build_array(
    public.employment_answer(p_workspace_id, p_member_id, v_terms, v_account, true)));
end;
$fn$;
revoke execute on function public.employment_terms_v1(uuid, uuid) from public, anon;
grant execute on function public.employment_terms_v1(uuid, uuid) to authenticated;

-- ── 6. the switch ───────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN UPGRADE 1353_employment_terms.sql
-- who was marked as employed is employed, since nobody knows when; who was not has no terms
insert into public.employment_terms (workspace_id, member_id, revision, term_id, cause)
select m.workspace_id, m.id, 1, gen_random_uuid(), 'carried_over'
  from public.member_employment e join public.members m on m.id = e.member_id
 where e.employed and m.status <> 'customer';
-- END UPGRADE

-- Switches somebody on or off, for member_employment_status, which has asked who is calling. On adds a term with an unknown
-- start, off takes that one back; terms with a date or an amount are changed on the employment page only.
create function public.employment_switch(p_workspace_id uuid, p_member uuid, p_employed boolean)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  t public.employment_terms;
begin
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'owner required' using errcode = 'DKN01';
  end if;
  if p_employed = public.employment_on(p_member, public.workspace_today(p_workspace_id)) then
    return;
  end if;
  select * into t from public.employment_current(p_member) c order by c.valid_from nulls first limit 1;
  -- on: only where no term is stated; off: only the bare term the switch itself makes
  if (p_employed and t.id is not null)
     or (not p_employed and (t.valid_from is not null or t.valid_until is not null or t.monthly_amount_minor is not null
                             or t.pay_basis <> '' or t.due_day is not null or t.employee_number <> '')) then
    raise exception 'use the employment page' using errcode = 'DKO01', detail = 'employment_page';
  end if;
  t.workspace_id := p_workspace_id;
  t.member_id := p_member;
  t.term_id := coalesce(t.term_id, gen_random_uuid());
  t.state := case when p_employed then 'stated' else 'withdrawn' end;
  t.pay_basis := '';
  t.employee_number := '';
  t.cause := 'switch';
  t.changed_by := (select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid());
  perform public.employment_write(t);
end;
$fn$;
revoke execute on function public.employment_switch(uuid, uuid, boolean) from public, anon, authenticated;

-- member_employment_status keeps its rights, its words and its answers; it asks the terms now. member_employment keeps the
-- last position of the switch, which the person's own export carries. Patched line by line: its text is old.
do $switch$
declare
  v_def text := pg_get_functiondef('public.member_employment_status(uuid,boolean)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  insert into public.member_employment(member_id,employed) values(p_member,p_employed)$o$,
    $n$  perform public.employment_switch(v_member.workspace_id, p_member, p_employed);
  insert into public.member_employment(member_id,employed) values(p_member,p_employed)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$ return coalesce((select employed from public.member_employment where member_id=p_member),false);$o$,
    $n$ return public.employment_on(p_member, public.workspace_today(v_member.workspace_id));$n$);
  if v_def is null then
    raise exception 'member_employment_status is not as expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$switch$;

-- ── 7. who asks whether somebody is employed, and the erasure of a membership ───────────────────────────────────────

-- The bank account of somebody who erases their membership, with every revision and the requests that stated it. Their row is
-- locked first, so an account being saved is written before this and goes too, or waits and is refused.
create function public.employee_bank_erase(p_workspace_id uuid, p_member uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  perform set_config('deskilo.employee_bank_erase', p_member::text, true);
  delete from public.employee_bank_revisions where workspace_id = p_workspace_id and member_id = p_member;
  perform set_config('deskilo.employee_bank_erase', '', true);
  perform public.request_answers_erase(p_workspace_id, array['employee_bank_save'], p_member);
end;
$fn$;
revoke execute on function public.employee_bank_erase(uuid, uuid) from public, anon, authenticated;

-- With employees on, whoever is engaged as an employee has terms of employment in force on the first day of the engagement,
-- or today where it names none. A trigger of its own, which reads the terms for a caller who may not. The row lock waits for
-- terms being written at this moment, and the question after it sees them.
create function public.session_practitioner_engagement_terms_rule()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if public.feature_effective(new.workspace_id, 'employees') then
    perform 1 from public.members m where m.id = new.member_id for key share;
    if not public.employment_on(new.member_id, coalesce((select e.valid_from from public.session_practitioner_engagements e
                                                          where e.id = new.engagement_id), public.workspace_today(new.workspace_id))) then
      raise exception 'this person has no terms of employment on the first day of the engagement'
        using errcode = 'DKO01', detail = 'employee_without_terms';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.session_practitioner_engagement_terms_rule() from public, anon, authenticated;
-- after the rule of the link itself, by its name: a person of another business is refused as before
create trigger session_practitioner_engagement_members_terms before insert on public.session_practitioner_engagement_members
  for each row execute function public.session_practitioner_engagement_terms_rule();

do $patch$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('public.erase_my_membership(uuid)',
     $a$  perform public.client_records_erase(p_workspace_id, v_me.id);$a$,
     $b$  perform public.client_records_erase(p_workspace_id, v_me.id);
  perform public.employee_bank_erase(p_workspace_id, v_me.id);$b$),
    ('public.session_practitioner_engagements_v1(uuid,uuid)',
     $a$coalesce((select me.employed from public.member_employment me where me.member_id = l_m.member_id), false)$a$,
     $b$public.employment_on(l_m.member_id, public.workspace_today(p_workspace_id))$b$)
  ) as x (signature, anchor, replacement) loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(r.signature::regprocedure), r.anchor, r.replacement);
    if v_def is null then
      raise exception '% is not as expected', r.signature using errcode = 'P0001';
    end if;
    execute v_def;
  end loop;
end
$patch$;

-- ── 8. the setup guide ──────────────────────────────────────────────────────────────────────────────────────────────

-- the step employees: the rights over pay, then the employment of each person (dart run tool/build_setup_steps.dart)
-- restates 1197
create or replace function public.setup_step_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json$[{"id":"basics","group":"open","milestone":"bookable","route":"/setup/step/basics","evidence":"basics","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"hours","group":"open","milestone":"bookable","route":"/setup/step/hours","evidence":"hours","feature":null,"required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"places","group":"open","milestone":"bookable","route":"/setup/step/places","evidence":"places","feature":"placeBooking","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"member_rights","group":"open","milestone":"bookable","route":"/setup/step/member_rights","evidence":"member_rights","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":1,"secret":false},{"id":"invite","group":"open","milestone":"bookable","route":"/setup/step/invite","evidence":"invite","feature":null,"required":false,"depends_on":["member_rights"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"pricing","group":"run","milestone":"money","route":"/setup/step/pricing","evidence":"pricing","feature":"moneyTab","also_needs":"placeBooking","required":true,"depends_on":[],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"services","group":"run","milestone":"money","route":"/setup/step/services","evidence":"services","feature":"services","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_services","group":"run","milestone":"bookable","route":"/services","evidence":"session_services","feature":"sessions","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_practitioners","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"session_practitioners","feature":"sessions","required":true,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rooms","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"session_rooms","feature":"sessions","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"session_timetable","group":"run","milestone":"bookable","route":"/sessions/timetable","evidence":"session_timetable","feature":"sessions","required":true,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"session_passes","group":"run","milestone":"money","route":"/sessions/products","evidence":"session_passes","feature":"sessionPasses","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rules","group":"run","milestone":"bookable","route":"/services","evidence":"manual","feature":"sessions","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_roles","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"shared_roles","feature":"sessions","required":false,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_room","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"shared_room","feature":"sessions","also_needs":"placeBooking","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"space_rental","group":"run","milestone":"money","route":"/money/space-rental","evidence":"space_rental","feature":"spaceRental","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"payment_methods","group":"run","milestone":"money","route":"/setup/step/payment_methods","evidence":"payment_methods","feature":"moneyTab","required":true,"depends_on":["pricing"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"online_payments","group":"run","milestone":"money","route":"/setup/step/online_payments","evidence":"online_payments","feature":"onlinePayments","required":true,"depends_on":["payment_methods"],"actor":"operator","estimate_minutes":5,"secret":true},{"id":"approvals","group":"run","milestone":"money","route":"/setup/step/approvals","evidence":"approvals","feature":null,"required":true,"depends_on":["invite"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"new_members","group":"run","milestone":"live","route":"/setup/step/new_members","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"notifications","group":"run","milestone":"live","route":"/setup/step/notifications","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"limits","group":"run","milestone":"live","route":"/setup/step/limits","evidence":"manual","feature":"bookingPolicies","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"kiosk","group":"run","milestone":"live","route":"/setup/step/kiosk","evidence":"kiosk","feature":"kioskMode","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"purchases","group":"run","milestone":"money","route":"/setup/step/purchases","evidence":"purchases","feature":"purchases","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"lease","group":"run","milestone":"money","route":"/setup/step/lease","evidence":"lease","feature":"premisesLease","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"assets","group":"run","milestone":"money","route":"/setup/step/assets","evidence":"assets","feature":"assetRegister","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"look","group":"run","milestone":"live","route":"/setup/step/look","evidence":"look","feature":"workspaceBranding","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"public_page","group":"run","milestone":"live","route":"/setup/step/public_page","evidence":"public_page","feature":"publicListings","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"client_records","group":"run","milestone":"live","route":"/setup/step/client_records","evidence":"manual","feature":"clientRecords","required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"employees","group":"run","milestone":"live","route":"/setup/step/employees","evidence":"manual","feature":"employees","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"legal_identity","group":"grow","milestone":"invoice","route":"/setup/step/legal_identity","evidence":"legal_identity","feature":"invoicing","required":true,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"vat","group":"grow","milestone":"invoice","route":"/setup/step/vat","evidence":"vat","feature":"vatManagement","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"numbering","group":"grow","milestone":"invoice","route":"/setup/step/numbering","evidence":"numbering","feature":"numberSequences","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"documents","group":"grow","milestone":"invoice","route":"/setup/step/documents","evidence":"documents","feature":"invoicePdfTemplate","required":false,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"einvoicing","group":"grow","milestone":"invoice","route":"/setup/step/einvoicing","evidence":"einvoicing","feature":"einvoiceCustomerDelivery","required":true,"depends_on":["legal_identity","numbering"],"actor":"owner","estimate_minutes":15,"secret":true},{"id":"accounting","group":"grow","milestone":"invoice","route":"/setup/step/accounting","evidence":"accounting","feature":"accountingBook","required":true,"depends_on":["vat"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"reminders","group":"grow","milestone":"invoice","route":"/setup/step/reminders","evidence":"reminders","feature":"dunning","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"first_booking","group":"launch","milestone":"live","route":"/reserve","evidence":"first_booking","feature":"placeBooking","required":true,"depends_on":["places","member_rights"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"recovery","group":"launch","milestone":"live","route":"/workspace-settings","evidence":"recovery","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"assistant","group":"launch","milestone":"live","route":"/settings/assistant-setup","evidence":"assistant","feature":"mcpAccess","required":false,"depends_on":[],"actor":"operator","estimate_minutes":5,"secret":false}]$json$::jsonb;
$fn$;
revoke execute on function public.setup_step_catalogue() from public, anon;
grant execute on function public.setup_step_catalogue() to authenticated;

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the level community/organised lists employees (dart run tool/build_setup_steps.dart)
-- restates 1342
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords","memberAbsences","employees"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr","sessionFreelanceFees"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["multiSite","environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1353);
