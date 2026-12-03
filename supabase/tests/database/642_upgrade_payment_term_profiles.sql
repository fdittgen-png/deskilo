-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4540 -- the upgrade of 1013 (#4522) over businesses in the shape before it: the payment terms were the clause texts each
-- business prints (workspaces.invoice_legal), the days before an invoice falls due were the dunning setting, a member could have
-- clauses of their own and a supplier its days, and there was no profile. The businesses hold the odd ones: clauses with edge
-- spaces, a blank clause and a key that is no clause beside them, with the days set by the business; the same clause text in a
-- second business that never set the days; a business whose clauses are all blank; one with none. The block between the UPGRADE
-- markers is 1013's own text (test/lint/master_upgrade_fixtures_test.dart holds it verbatim); the assertions read that every clause
-- typed is in the business's first profile, the days in force are its days, it is the default only where the business set them,
-- and nothing typed before is rewritten: the clauses, the member's own, the supplier's days (1060 then points a supplier that
-- states days at its business's built-in net_<days> profile, its days as typed). Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004540' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.profile(p_ws uuid) returns public.payment_term_profiles language sql stable as $f$
  select * from public.payment_term_profiles where workspace_id = p_ws and code = 'workspace_default'
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'upgrade4540d@example.test', '', now(), now(), now());

-- ── the shape before 1013: clause texts on the business, days in a setting, no profile ──
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, invoice_legal) values
  (pg_temp.u(131), 'Upgrade 4540 terms A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true}',
   '{"payment_terms": "  Payment at 30 days net  ", "escompte": "  ", "late_penalty": "Three times the legal rate",
     "recovery_indemnity": "40 EUR", "footer": "not a clause"}'),
  (pg_temp.u(132), 'Upgrade 4540 terms B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true}',
   '{"payment_terms": "Payment at 30 days net"}'),
  (pg_temp.u(133), 'Upgrade 4540 terms C', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true}',
   '{"payment_terms": "   ", "escompte": ""}'),
  (pg_temp.u(134), 'Upgrade 4540 terms D', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true}', '{}');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(131), 'dunning.first_after_days', '45'::jsonb);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, payment_terms) values
  (pg_temp.u(231), pg_temp.u(131), pg_temp.u(1), true, true, 'active', '2026-01-01', '{"payment_terms": "On receipt"}');
insert into public.suppliers (id, workspace_id, supplier_number, name, payment_term_days)
values (pg_temp.u(431), pg_temp.u(131), 'S-4540', 'Paper Co', 60);
create temp table typed as
  select w.id, w.invoice_legal, m.payment_terms, s.payment_term_days
    from public.workspaces w
    left join public.members m on m.id = pg_temp.u(231) and m.workspace_id = w.id
    left join public.suppliers s on s.id = pg_temp.u(431) and s.workspace_id = w.id
   where w.id in (pg_temp.u(131), pg_temp.u(132), pg_temp.u(133), pg_temp.u(134));

-- BEGIN UPGRADE 1013_payment_term_profiles.sql
insert into public.payment_term_profiles (workspace_id, code, built_in, sort_order, due_days, clauses, is_default)
select w.id, 'workspace_default', true, 10,
       least(greatest(coalesce((public.setting_value(w.id, 'dunning.first_after_days') #>> '{}')::int, 30), 0), 365),
       public.payment_terms_clean(w.invoice_legal),
       public.setting_origin(w.id, 'dunning.first_after_days') = 'workspace'
  from public.workspaces w
 where public.payment_terms_clean(w.invoice_legal) <> '{}'::jsonb
on conflict (workspace_id, code) do nothing;
-- END UPGRADE

-- ── nothing typed is lost ──
select is((select count(*) from typed t, jsonb_each_text(t.invoice_legal) c
            where c.key in ('payment_terms', 'escompte', 'late_penalty', 'recovery_indemnity') and btrim(c.value) <> ''
              and (pg_temp.profile(t.id)).clauses ->> c.key is distinct from btrim(c.value))::int, 0,
  'every clause typed is a clause of the business''s first profile, edge spaces aside');
select is((select count(*) from typed t join public.workspaces w on w.id = t.id where w.invoice_legal is distinct from t.invoice_legal)::int
          + (select count(*) from typed t join public.members m on m.id = pg_temp.u(231) and m.workspace_id = t.id
              where m.payment_terms is distinct from t.payment_terms or m.payment_term_profile_id is not null)::int
          -- #4522/1060: a supplier that states days is on its business's built-in net_<days> profile; its days stay as typed
          + (select count(*) from typed t join public.suppliers s on s.id = pg_temp.u(431) and s.workspace_id = t.id
              where s.payment_term_days is distinct from t.payment_term_days
                 or s.payment_term_profile_id is distinct from (
                      select p.id from public.payment_term_profiles p
                       where p.workspace_id = s.workspace_id and p.built_in and p.code = 'net_' || s.payment_term_days))::int, 0,
  'nothing typed before is rewritten: the business''s clauses (the blank one and the key that is no clause too), the member''s own, the supplier''s days (its profile is only 1060''s net_<days>)');

-- ── the odd ones ──
select is((pg_temp.profile(pg_temp.u(131))).clauses,
  '{"payment_terms": "Payment at 30 days net", "late_penalty": "Three times the legal rate", "recovery_indemnity": "40 EUR"}'::jsonb,
  'the profile keeps the clauses, not the blank one nor the key that is no clause');
select is((pg_temp.profile(pg_temp.u(131))).due_days || '|' || (pg_temp.profile(pg_temp.u(131))).is_default || '|' || (pg_temp.profile(pg_temp.u(131))).built_in, '45|true|true',
  'the days the business set are the profile''s, and it is the business''s default');
select is((pg_temp.profile(pg_temp.u(132))).due_days, (public.setting_value(pg_temp.u(132), 'dunning.first_after_days') #>> '{}')::int,
  'a business that never set the days takes the days in force');
select is((pg_temp.profile(pg_temp.u(132))).is_default, false, 'and its profile is not the default, so its invoices fall due as before');
select ok((pg_temp.profile(pg_temp.u(132))).id <> (pg_temp.profile(pg_temp.u(131))).id
          and (pg_temp.profile(pg_temp.u(132))).clauses = '{"payment_terms": "Payment at 30 days net"}'::jsonb,
  'the same clause in another business is that business''s own profile');
select is((select count(*) from public.payment_term_profiles where workspace_id = pg_temp.u(133))::int, 0,
  'clauses that are all blank make no profile');
select is((select count(*) from public.payment_term_profiles where workspace_id = pg_temp.u(134))::int, 0,
  'nor do none');

select * from finish();
rollback;
