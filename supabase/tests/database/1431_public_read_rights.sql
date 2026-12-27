-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1431: the read right of the declaration of the personal home is given again
-- on a server that lacks it, nothing else is opened, and the question of the
-- daily check (scripts/public_grants.sql, word for word) sees a right that is
-- missing and one that no migration gives.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(15);

select is((select version >= 1431 from public.deskilo_schema_version), true, 'the schema is at 1431 or later');

-- The question of the daily check, as a view of this transaction.
create view pg_temp.rights as
-- BEGIN QUESTION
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
select line from lines order by line
-- END QUESTION
;
create temp table before_loss as select line from pg_temp.rights;

select is((select count(*)::int from before_loss where line in (
    'installation_identity.personal_home_kind anon select',
    'installation_identity.personal_home_url anon select',
    'installation_identity.personal_home_key anon select',
    'installation_identity.personal_home_kind authenticated select',
    'installation_identity.personal_home_url authenticated select',
    'installation_identity.personal_home_key authenticated select')), 6,
  'the migrations give the three columns to both roles');

-- ── a server that lost the right ─────────────────────────────────────────────
revoke select (personal_home_kind, personal_home_url, personal_home_key)
  on public.installation_identity from anon, authenticated;
set local role anon;
select throws_ok('select personal_home_kind from public.installation_identity', '42501', null,
  'without the right the declaration is refused');
select lives_ok('select roles from public.installation_identity',
  'while the columns of the other migrations are answered');
reset role;
select is((select count(*)::int from (select line from before_loss except select line from pg_temp.rights) m), 6,
  'the question names each right that is missing');

-- ── the statement of the migration ───────────────────────────────────────────
-- BEGIN UPGRADE 1431_public_read_rights.sql
grant select (personal_home_kind, personal_home_url, personal_home_key)
  on public.installation_identity to anon, authenticated;
-- END UPGRADE
set local role anon;
select is((select personal_home_kind from public.installation_identity), 'unset',
  'somebody who is not signed in reads the declaration again');
select throws_ok('update public.installation_identity set personal_home_kind = ''self''', '42501', null,
  'and changes nothing');
reset role;
set local role authenticated;
select lives_ok('select personal_home_kind, personal_home_url, personal_home_key from public.installation_identity',
  'somebody who is signed in reads it too');
reset role;
select is_empty('select line from pg_temp.rights except select line from before_loss',
  'nothing else is opened');
select is_empty('select line from before_loss except select line from pg_temp.rights',
  'and nothing is missing any more');

-- ── one right taken away, another one added ──────────────────────────────────
revoke select (personal_home_url) on public.installation_identity from anon;
grant update (bio) on public.public_person_cards to anon;
select is(array(select line from before_loss except select line from pg_temp.rights),
  array['installation_identity.personal_home_url anon select'], 'the missing right is named, alone');
select is(array(select line from pg_temp.rights except select line from before_loss),
  array['public_person_cards.bio anon update'], 'the additional right is named, alone');

-- ── a right given to everybody counts for both roles ─────────────────────────
grant delete on public.public_person_cards to public;
select is(array(select line from pg_temp.rights where line like 'public_person_cards %delete' order by 1),
  array['public_person_cards anon delete', 'public_person_cards authenticated delete'],
  'a right of PUBLIC is a right of both');

-- ── a right on the whole table covers its columns ────────────────────────────
grant select on public.installation_identity to anon;
select is((select array_agg(line order by line collate "C") from pg_temp.rights
            where line like 'installation_identity% anon %'),
  array['installation_identity anon select'], 'the table is named once, not each column again');
-- ── rights that neither read nor write a row ─────────────────────────────────
grant truncate, references, trigger on public.installation_identity to anon;
select is((select count(*)::int from pg_temp.rights where line like 'installation_identity% anon %'), 1,
  'a right that neither reads nor writes a row is not listed');

select * from finish();
rollback;
