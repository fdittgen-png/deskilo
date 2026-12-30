-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4396 step 2 (1047): the tables the workspace export writes whole are rows of export_tables. Every row names a table of
-- the business (it has workspace_id); the export answers them in the rows' order; a table a right guards is left out for
-- whoever lacks that right (viewFinances: the till's cash and the track IDs; workspaceSettings: the filing profiles and
-- the privacy records); a table appended later is written last. No client reads or writes the rows. Rolled back.
begin;
select plan(10);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- the tables the export answers, as user n of business 101, in its order
create or replace function pg_temp.exported(n int) returns text[] language plpgsql as $f$
declare v text[];
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  select array_agg(e ->> 'table' order by o) into v
    from jsonb_array_elements(public.export_workspace_records(pg_temp.u(101))) with ordinality x (e, o);
  reset role;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'export4396-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Export rows', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{}', '{"member": ["exportData"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');

select is((select count(*)::int from public.export_tables t
            where not exists (select 1 from information_schema.columns c
                               where c.table_schema = 'public' and c.table_name = t.table_name and c.column_name = 'workspace_id')), 0,
  'every row names a table of the business: it exists and has workspace_id');
select ok((select bool_and(ord > lag_ord) from (select ord, lag(ord) over (order by ord) lag_ord from public.export_tables) x where lag_ord is not null)
          and (select count(*) from public.export_tables) > 100, 'the rows hold the whole list (119 at 1047), in a strict order');
select is((select string_agg(required_permission || ':' || table_name, ' ' order by required_permission, table_name)
             from public.export_tables where required_permission is not null),
  'administerClientRecords:client_record_holds auditClientRecords:client_record_disposals auditClientRecords:client_record_exports manageConfiguration:workspace_clock_changes manageConfiguration:workspace_clock_days managePay:employee_bank_revisions managePay:employment_terms '
  || 'managePurchases:session_practitioner_engagement_suppliers manageServices:session_bookings manageServices:session_change_sets manageServices:session_enrolments manageServices:session_entitlement_freezes '
  || 'manageServices:session_entitlement_uses manageServices:session_entitlements manageServices:session_join_requests manageServices:session_notes manageServices:session_notice_attempts manageServices:session_notice_choices '
  || 'manageServices:session_notice_deliveries manageServices:session_notices manageServices:session_practitioner_engagement_hours manageServices:session_practitioner_engagement_rooms manageServices:session_practitioner_engagement_services manageServices:session_practitioner_engagements manageServices:session_practitioner_travel manageServices:session_practitioners '
  || 'manageServices:session_requests manageServices:session_room_reservations manageServices:session_rule_versions '
  || 'manageServices:session_subscription_changes manageServices:session_subscription_periods manageServices:session_subscriptions '
  || 'viewFinances:counter_cash_entries viewFinances:counter_day_closes viewFinances:counter_discount_approvals viewFinances:counter_grand_totals viewFinances:counter_journal_entries viewFinances:counter_offline_sales viewFinances:counter_payment_reversals viewFinances:counter_second_person_approvals viewFinances:counter_till_sessions '
  || 'viewFinances:invoice_line_tracks viewFinances:payment_adjustment_answers viewFinances:payment_adjustments viewFinances:session_deposits viewFinances:session_fee_lines viewFinances:session_fee_rules viewFinances:session_fee_statements viewFinances:session_place_purchases '
  || 'viewFinances:session_practitioner_billing_customers viewFinances:session_room_hire_charges viewFinances:session_room_hires viewFinances:session_withdrawal_notices viewFinances:session_withdrawal_steps viewFinances:small_business_till_told viewPay:session_practitioner_engagement_members workspaceSettings:command_request workspaceSettings:conversation_whatsapp_groups workspaceSettings:privacy_data_stores workspaceSettings:retention_policies workspaceSettings:vat_filing_profiles'
  || ' workspaceSettings:workspace_whatsapp_group_roles workspaceSettings:workspace_whatsapp_groups',
  'sixty tables need a right beyond exportData: who chose the date of a test business and the jobs of its days under the configuration right, the studio''s practitioners, their engagements, the services each covers and the minutes between two places under the services'' right, their member links under the pay right and their supplier links under the purchases right (#4352), bookings and enrolments (#3630), the planner''s drafts (#3636), what each person holds, its uses and freezes, and the monthly subscriptions, their months and changes (#3633), the booking rules, requests and notices (#3632), the notices'' choices, deliveries and attempts (#3639), the sessions'' notes (#5253), what a payment provider paid back or disputed, the requests to join a class, the rooms'' reservations, what hiring one costs, is owed and is invoiced to, the till''s cash, its discount approvals and those of a second person, its journal and perpetual totals (#4371), its payment reversals (#5031), the appointments'' deposits (#3637), the places bought for a class, what the freelance teachers earn, their statements and lines, the withdrawal notices with their steps and the track IDs, the filing profiles, the privacy records and the requests the money commands answered once (#4674), the client records'' holds under their administrator''s right (#4182), the limits for small businesses whose reason has been read under the right to the finances, and who exported a client''s record and who disposed of one under the right to the list of reads, and the WhatsApp groups with their roles and the conversations tied to them under the settings'' right');
select is(pg_temp.exported(1), (select array_agg(table_name order by ord) from public.export_tables),
  'the owner''s export answers every table, in the rows'' order');
select is(pg_temp.exported(2), (select array_agg(table_name order by ord) from public.export_tables where required_permission is null),
  'a member who may only export reads every table but the twelve');

-- the client records' holds are written only for an exporter holding the records' administrator right (#4182)
select ok(not ('client_record_holds' = any (pg_temp.exported(2))),
  'without the client records'' administrator right the export leaves the client records'' holds out');
update public.workspaces set role_permissions = '{"member": ["exportData", "administerClientRecords"]}' where id = pg_temp.u(101);
select ok('client_record_holds' = any (pg_temp.exported(2)),
  'with the client records'' administrator right the export writes the client records'' holds');
update public.workspaces set role_permissions = '{"member": ["exportData"]}' where id = pg_temp.u(101);

-- a table appended later is written last
create table public.zz_export_probe (id uuid primary key default gen_random_uuid(), workspace_id uuid, created_datetime timestamptz default now());
insert into public.export_tables (table_name) values ('zz_export_probe');
select is((pg_temp.exported(1))[array_length(pg_temp.exported(1), 1)], 'zz_export_probe', 'a table appended to the rows is exported last');
delete from public.export_tables where table_name = 'zz_export_probe';

select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
set local role authenticated;
select throws_ok($$select count(*) from public.export_tables$$, '42501', null, 'no client reads the rows');
select throws_ok($$insert into public.export_tables (table_name) values ('x')$$, '42501', null, 'no client writes a row');
reset role;

select * from finish();
rollback;
