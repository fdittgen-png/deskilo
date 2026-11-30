-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4540 -- the upgrade of 0998 (#4512) over purchases in the shape before it: a purchase carried its category as a text the owner
-- typed, with no record behind it. Two businesses hold drafts with the same word typed three ways ('Travel', ' travel ', 'TRAVEL'),
-- blank ones ('' and spaces), a word that is a built-in code in another case ('Coffee'), a word no category of the business
-- matches ('Équipement & outils'), and a submitted purchase ('Rent'), which is frozen. The block between the UPGRADE markers is
-- 0998's own text (test/lint/master_upgrade_fixtures_test.dart holds it verbatim); the assertions read that every text is kept
-- as typed, every non-blank draft names a category of its own business whose label or code is that text, the three spellings
-- are one category, the frozen purchase is untouched, and each business keeps its own. Rolled back.
begin;
select plan(12);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004540' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.cat_of(p_doc int) returns public.expense_categories language sql stable as $f$
  select c.* from public.purchase_documents d join public.expense_categories c on c.id = d.category_id where d.id = pg_temp.u(p_doc)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'upgrade4540a@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Upgrade 4540 A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"purchases": true}'),
  (pg_temp.u(102), 'Upgrade 4540 B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"purchases": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');

-- ── the shape before 0998: the category is the text typed on the purchase ──
insert into public.purchase_documents (id, workspace_id, kind, currency, submitter_member_id, payer_kind, state, category)
select pg_temp.u(d), pg_temp.u(ws), 'bill', 'EUR', pg_temp.u(m), 'workspace', st, txt
  from (values (301, 101, 201, 'draft', 'Travel'),
               (302, 101, 201, 'draft', ' travel '),
               (303, 101, 201, 'draft', 'TRAVEL'),
               (304, 101, 201, 'draft', ''),
               (305, 101, 201, 'draft', '   '),
               (306, 101, 201, 'draft', 'Coffee'),
               (307, 101, 201, 'draft', 'Équipement & outils'),
               (308, 101, 201, 'pending', 'Rent'),
               (309, 102, 202, 'draft', 'Travel')) v (d, ws, m, st, txt);
create temp table typed as
  select id, workspace_id, state, category from public.purchase_documents where workspace_id in (pg_temp.u(101), pg_temp.u(102));
create temp table listed as
  select workspace_id, count(*) as n from public.expense_categories where workspace_id in (pg_temp.u(101), pg_temp.u(102)) group by 1;

-- BEGIN UPGRADE 0998_expense_categories.sql
insert into public.expense_categories (workspace_id, code, label)
select d.workspace_id, 'c_' || left(md5(d.workspace_id::text || '|' || lower(btrim(d.category))), 8), min(left(btrim(d.category), 80))
  from public.purchase_documents d
 where d.state = 'draft' and btrim(d.category) <> ''
   and not exists (select 1 from public.expense_categories c
                    where c.workspace_id = d.workspace_id and c.code = lower(btrim(d.category)))
 group by d.workspace_id, lower(btrim(d.category))
on conflict (workspace_id, code) do nothing;

update public.purchase_documents d set category_id = c.id
  from public.expense_categories c
 where c.workspace_id = d.workspace_id and d.state = 'draft' and d.category_id is null and btrim(d.category) <> ''
   and (c.code = lower(btrim(d.category)) or c.code = 'c_' || left(md5(d.workspace_id::text || '|' || lower(btrim(d.category))), 8));
-- END UPGRADE

-- ── nothing typed is lost ──
select is((select count(*) from typed t join public.purchase_documents d on d.id = t.id
            where d.category is distinct from t.category or d.state is distinct from t.state)::int, 0,
  'every purchase keeps the text it was typed with, blanks and the frozen one included');
select is((select count(*) from typed t join public.purchase_documents d on d.id = t.id
            where t.state = 'draft' and btrim(t.category) <> '' and d.category_id is null)::int, 0,
  'every draft with a text names a category');
select is((select count(*) from typed t join public.purchase_documents d on d.id = t.id
             join public.expense_categories c on c.id = d.category_id
            where c.workspace_id <> t.workspace_id
               or lower(btrim(t.category)) not in (c.code, lower(btrim(c.label))))::int, 0,
  'and that category is of its own business, its label or its code the text as typed (case and edge spaces aside)');

-- ── the odd ones ──
select is((select count(distinct d.category_id) from public.purchase_documents d where d.id in (pg_temp.u(301), pg_temp.u(302), pg_temp.u(303)))::int, 1,
  'one word typed three ways is one category');
select is(lower((pg_temp.cat_of(301)).label), 'travel', 'labelled with the word');
select is((select count(*) from public.purchase_documents d where d.id in (pg_temp.u(304), pg_temp.u(305)) and d.category_id is null)::int, 2,
  'a blank text names no category and stays blank');
select is((pg_temp.cat_of(306)).code || '|' || (pg_temp.cat_of(306)).built_in, 'coffee|true',
  'a built-in code typed in another case is the built-in category');
select is((pg_temp.cat_of(307)).label, 'Équipement & outils', 'a word no category matches becomes one, its label exactly as typed');
select is((select category_id from public.purchase_documents where id = pg_temp.u(308)), null::uuid,
  'a submitted purchase is frozen: it keeps its text and names no category');
select is((select count(*) from public.expense_categories where workspace_id = pg_temp.u(101) and lower(btrim(label)) = 'rent')::int, 0,
  'and its text makes none');
select ok((pg_temp.cat_of(309)).workspace_id = pg_temp.u(102) and (pg_temp.cat_of(309)).id <> (pg_temp.cat_of(301)).id,
  'the same word in another business is that business''s own category');
select is((select string_agg(c.workspace_id::text || ':' || (c.n - coalesce(l.n, 0)), ',' order by c.workspace_id)
             from (select workspace_id, count(*) as n from public.expense_categories
                    where workspace_id in (pg_temp.u(101), pg_temp.u(102)) group by 1) c
             left join listed l on l.workspace_id = c.workspace_id),
  pg_temp.u(101)::text || ':2,' || pg_temp.u(102)::text || ':1',
  'the upgrade makes one category per distinct word: two in the first business, one in the second');

select * from finish();
rollback;
