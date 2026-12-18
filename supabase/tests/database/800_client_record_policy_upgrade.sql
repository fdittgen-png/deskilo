-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4182 (1197): the retention policies kept from before take the client records' terms. Policies in the shape before
-- (one with no period, one retired, two businesses' policies of the same name) go through 1197's own upgrade: each keeps
-- its name, period, basis and retirement, and reads version 1, operational, clocked from the last contact and anonymised
-- at its end. A change of its terms afterwards raises its version; a save that changes none keeps it.
-- The block between the UPGRADE markers is 1197's own text. Rolled back.
--
-- Why the rows from before are written with the ordinary triggers off: this file writes them, changes the table's shape
-- and updates them in ONE transaction, which no installation does. Within a transaction, system_columns_stamp (the
-- zz_system_columns_stamp trigger, the last to run) keeps jsonb_populate_record's column list of the row type it saw
-- first; written through it before the upgrade, a later update in the same transaction rebuilds the row from that
-- shorter list, and the columns the upgrade added fall back to their defaults (version 1, anonymise) after the version
-- trigger has raised the version. The preview showed exactly that: the version trigger set 2, the stamp's row read 1.
-- An installation upgrades in the migration's own transaction, which writes no policy before it, and every later
-- transaction starts with a fresh list; so these rows are inserted as a restore would insert them (the triggers off,
-- the stamp's company set by hand), and the updates below show what an installation sees after the upgrade.
begin;
select plan(5);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041821' || lpad(n::text, 4, '0'))::uuid;
$$;

-- the shape before 1197
alter table public.retention_policies
  drop column version, drop column effective_from, drop column category, drop column clock_start, drop column end_action;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cr4182u-1@example.test',
        '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Policies One', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Policies Two', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
set local session_replication_role = replica;
insert into public.retention_policies (id, workspace_id, company_id, name, period_months, basis, retired_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(101), 'Members', 60, 'The contract''s term', null),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(101), 'Correspondence', null, 'As long as the claim may be raised', null),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(101), 'Old rule', 12, 'Replaced', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(102), 'Members', 24, 'Our own rule', null);
set local session_replication_role = origin;
create temp table before_upgrade as
  select id, workspace_id, name, period_months, basis, retired_at from public.retention_policies
   where id in (pg_temp.u(201), pg_temp.u(202), pg_temp.u(203), pg_temp.u(204));

-- BEGIN UPGRADE 1197_client_records.sql
alter table public.retention_policies
  add column version integer not null default 1 check (version >= 1),
  add column effective_from date,
  add column category text not null default 'operational' check (category in ('operational', 'sensitive')),
  add column clock_start text not null default 'last_contact' check (clock_start in ('last_contact', 'record_date')),
  add column end_action text not null default 'anonymise' check (end_action in ('anonymise', 'erase', 'archive'));
-- END UPGRADE

select is((select count(*)::int from before_upgrade b join public.retention_policies p using (id)
            where (p.workspace_id, p.name, p.period_months, p.basis, p.retired_at)
                  is not distinct from (b.workspace_id, b.name, b.period_months, b.basis, b.retired_at)), 4,
          'every policy keeps its business, name, period, basis and retirement');
select is((select count(*)::int from public.retention_policies
            where id in (pg_temp.u(201), pg_temp.u(202), pg_temp.u(203), pg_temp.u(204))
              and version = 1 and category = 'operational' and clock_start = 'last_contact' and end_action = 'anonymise'
              and effective_from is null), 4,
          'and reads version 1, operational, clocked from the last contact, anonymised at its end');
select is((select period_months from public.retention_policies where id = pg_temp.u(202)), null::int,
          'a policy with no period still has none');
update public.retention_policies set end_action = 'archive' where id = pg_temp.u(201);
select is((select version || ' ' || end_action from public.retention_policies where id = pg_temp.u(201)), '2 archive',
          'a change of its terms raises its version');
update public.retention_policies set name = name where id = pg_temp.u(204);
select is((select version from public.retention_policies where id = pg_temp.u(204)), 1,
          'a save that changes no term keeps it');

select * from finish();
rollback;
