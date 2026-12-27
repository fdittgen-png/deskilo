-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who may read or write what in the public schema: one line for each table,
-- view or column and each right of anon and authenticated, as
--   <table>[.<column>] <role> <right>
-- The migrations' answer is assets/instance/grants.txt (scripts/grants_check.sh
-- writes and compares it); the installation's answer is asked by the doctor
-- with this same text (publicGrantsSql in instance_grants.dart, kept equal by
-- test/lint/grants_manifest_test.dart).
--
-- A right given to PUBLIC counts for both roles. A column is only named where
-- the table itself does not give the right already. What belongs to an
-- extension stays out, and so do the rights that neither read nor write a row
-- (truncate, references, trigger, maintain): the platforms differ in them.
with relations as (
  select c.oid, c.relname::text as name, c.relacl
    from pg_catalog.pg_class c
   where c.relnamespace = 'public'::pg_catalog.regnamespace
     and c.relkind in ('r', 'p', 'v', 'm', 'f')
     and not exists (select 1 from pg_catalog.pg_depend d
                      where d.classid = 'pg_catalog.pg_class'::pg_catalog.regclass
                        and d.objid = c.oid and d.deptype = 'e')
), roles as (
  select r.oid, r.rolname::text as name
    from pg_catalog.pg_roles r where r.rolname in ('anon', 'authenticated')
), on_relations as (
  select distinct t.oid, t.name, r.name as role, a.privilege_type as granted
    from relations t
   cross join lateral pg_catalog.aclexplode(t.relacl) a
    join roles r on a.grantee in (0, r.oid)
   where a.privilege_type in ('SELECT', 'INSERT', 'UPDATE', 'DELETE')
), on_columns as (
  select distinct t.oid, t.name || '.' || c.attname as name, r.name as role,
         a.privilege_type as granted
    from relations t
    join pg_catalog.pg_attribute c
      on c.attrelid = t.oid and c.attnum > 0 and not c.attisdropped
   cross join lateral pg_catalog.aclexplode(c.attacl) a
    join roles r on a.grantee in (0, r.oid)
   where a.privilege_type in ('SELECT', 'INSERT', 'UPDATE')
     and not exists (select 1 from on_relations o
                      where o.oid = t.oid and o.role = r.name
                        and o.granted = a.privilege_type)
), lines as (
  select (name || ' ' || role || ' ' || lower(granted)) collate "C" as line from on_relations
  union all
  select (name || ' ' || role || ' ' || lower(granted)) collate "C" from on_columns
)
select line from lines order by line;
