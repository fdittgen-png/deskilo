-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The upgrade of 1378 over the categories of costs a business had before it: the built-in category of bank charges is new.
-- Six businesses hold their categories as the server had them: one with the built-in ones only, one that made
-- "Bankgebühren" itself, one that typed " Bank FEES " and retired it, one that gave a built-in category that name and
-- retired another, one without any category, and one that made a category of another name. The block between the UPGRADE
-- markers is the migration's own text (test/lint/master_upgrade_fixtures_test.dart holds it verbatim). The assertions
-- read that no category from before changes, and that the new one comes only where the business had none of its name.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001378' || lpad(n::text, 4, 'b'))::uuid;
$$;
-- The categories of business [n] that are not built in, or are the new one: code, name, retired or not.
create function pg_temp.said(n int) returns text language sql stable as $$
  select coalesce(string_agg(concat_ws(' ', code, '"' || label || '"', case when retired_at is null then 'live' else 'retired' end), ', '
                             order by code collate "C"), 'none')
    from public.expense_categories where workspace_id = pg_temp.u(n) and (label <> '' or code = 'bank_charges');
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'upgrade1378@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
select pg_temp.u(n), 'Upgrade 1378 ' || n, 'CH', 'CHF', 'Europe/Zurich', pg_temp.u(1) from generate_series(101, 106) n;

-- ── the shape before 1378: no business has the built-in category of bank charges ──
-- A category is retired, never deleted: only without its triggers can this test leave out the new one.
set local session_replication_role = replica;
delete from public.expense_categories where workspace_id in (select pg_temp.u(n) from generate_series(101, 106) n)
   and (code = 'bank_charges' or workspace_id = pg_temp.u(105));
set local session_replication_role = origin;
insert into public.expense_categories (workspace_id, code, label, retired_at) values
  (pg_temp.u(102), 'c_own', 'Bankgebühren', null),
  (pg_temp.u(103), 'c_own', ' Bank FEES ', '2026-05-01'),
  (pg_temp.u(106), 'c_own', 'Bank interest', null);
update public.expense_categories set label = 'Frais bancaires' where workspace_id = pg_temp.u(104) and code = 'other';
update public.expense_categories set retired_at = '2026-05-01' where workspace_id = pg_temp.u(104) and code = 'coffee';
create temp table before as
  select to_jsonb(c) as was, c.id from public.expense_categories c where c.workspace_id in (select pg_temp.u(n) from generate_series(101, 106) n);

-- BEGIN UPGRADE 1378_bank_line_without_bill.sql
-- restates 1365
create or replace function public.expense_categories_seed(p_workspace_id uuid)
returns void language sql security definer set search_path = public as $fn$
  insert into public.expense_categories (workspace_id, code, built_in, sort_order, retired_at)
  select p_workspace_id, b.code, true, b.ord, case when b.retired then now() end
    from (values ('coffee', 10, false, '{}'::text[]), ('supplies', 20, false, '{}'), ('equipment', 30, false, '{}'),
                 ('rent', 34, false, '{rent,miete,loyer,alquiler,affitto}'),
                 ('subscriptions', 36, false, '{subscriptions,abonnements,suscripciones,abbonamenti}'),
                 ('bank_charges', 38, false, '{bank charges,bank fees,bankspesen,bankgebühren,frais bancaires,gastos bancarios,comisiones bancarias,spese bancarie,commissioni bancarie}'),
                 ('other', 40, false, '{}'), ('scheduled', 50, true, '{}')) as b (code, ord, retired, names)
   where not exists (select 1 from public.expense_categories c
                      where c.workspace_id = p_workspace_id and lower(btrim(c.label)) = any (b.names))
  on conflict (workspace_id, code) do nothing;
$fn$;
revoke execute on function public.expense_categories_seed(uuid) from public, anon, authenticated;
select public.expense_categories_seed(w.id) from public.workspaces w;
-- END UPGRADE

select is((select count(*)::int from before b left join public.expense_categories c on c.id = b.id where to_jsonb(c) is distinct from b.was), 0,
  'every category from before is as it was: its name as typed, retired or not');
select is(pg_temp.said(101), 'bank_charges "" live', 'a business with the built-in categories gets the one of bank charges');
select is(pg_temp.said(102), 'c_own "Bankgebühren" live', 'one that made it itself keeps its own and gets no second');
select is(pg_temp.said(103), 'c_own " Bank FEES " retired', 'one that retired it, typed with spaces and capitals, does not get it back');
select is(pg_temp.said(104), 'other "Frais bancaires" live', 'one that gave a built-in category that name gets no second');
select is(pg_temp.said(106), 'bank_charges "" live, c_own "Bank interest" live', 'a name that only starts alike is another category');
select is((select string_agg(code, ' ' order by sort_order) from public.expense_categories where workspace_id = pg_temp.u(105) and built_in and retired_at is null),
  'coffee supplies equipment rent subscriptions bank_charges other', 'a business without categories gets the built-in ones');
select is((select count(*)::int from public.expense_categories c where c.workspace_id in (select pg_temp.u(n) from generate_series(101, 104) n)
             and not exists (select 1 from before b where b.id = c.id)), 1, 'no other category appeared in the first four');
create temp table once as select count(*) as n from public.expense_categories;
select public.expense_categories_seed(w.id) from public.workspaces w;
select is((select count(*) from public.expense_categories), (select n from once), 'and the same again adds nothing');

select * from finish();
rollback;
