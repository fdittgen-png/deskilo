-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4522 (1062, FIN-15 PR b item 7): an invoice's legal snapshot freezes the payment-term profile in force -- the member's own,
-- else the business's default -- while the profiles are on, with its numbers and the business's currency. Under no profile, or
-- with the profiles off, the snapshot has no terms and is the one it always was. The statute of a late penalty and of a recovery
-- indemnity is reference data: France's, Germany's and the Union's. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004524' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.snap(p_ws int, p_member int) returns jsonb language sql as $f$
  select public.invoice_legal_snapshot(pg_temp.u(p_ws), pg_temp.u(p_member), '{"seller": {"country": "FR"}, "buyer": {"country": "FR"}}'::jsonb)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clauses4524-' || n || '@example.test', '',
       now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Clauses on', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "paymentTermProfiles": true}'),
  (pg_temp.u(102), 'Clauses off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "paymentTermProfiles": false}'),
  (pg_temp.u(103), 'No profile', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "paymentTermProfiles": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, end_of_month, discount_percent, discount_days,
                                          late_penalty_rate, recovery_indemnity_minor, is_default) values
  (pg_temp.u(301), pg_temp.u(101), 'p_default', 'Thirty', 30, true, 2, 10, 10, 4000, true),
  (pg_temp.u(302), pg_temp.u(101), 'p_quick', 'Quick', 7, false, null, null, null, null, false),
  (pg_temp.u(303), pg_temp.u(102), 'p_default', 'Thirty', 30, false, null, null, null, null, true);
update public.members set payment_term_profile_id = pg_temp.u(302) where id = pg_temp.u(202);

-- ── the profile in force ──
select is(pg_temp.snap(101, 201) -> 'terms',
          '{"code": "p_default", "due_days": 30, "end_of_month": true, "discount_percent": 2, "discount_days": 10,
            "late_penalty_rate": 10, "recovery_indemnity_minor": 4000, "currency": "EUR"}'::jsonb,
          'a member with no profile of their own is invoiced under the business''s default, its numbers frozen');
select is(pg_temp.snap(101, 202) #>> '{terms,code}', 'p_quick', 'a member''s own profile wins');
select is(pg_temp.snap(101, 202) -> 'terms' ->> 'late_penalty_rate', null, 'what the profile does not state is frozen as nothing');
select ok(pg_temp.snap(101, 201) ->> 'fingerprint' <> '', 'the fingerprint covers the terms');

-- ── no terms ──
select ok(not (pg_temp.snap(102, 203) ? 'terms'), 'while the profiles are off nothing is frozen');
select ok(not (pg_temp.snap(103, 204) ? 'terms'), 'a business with no profile freezes none');
select is((select count(*)::int from jsonb_object_keys(pg_temp.snap(103, 204))),
          (select count(*)::int from jsonb_object_keys(pg_temp.snap(102, 203))), 'and its snapshot keeps the keys it always had');

-- ── the statute is reference data ──
select is((select string_agg(country || ':' || key, ',' order by country, key) from public.tax_reference
            where domain = 'exemption_text' and key in ('late_penalty', 'recovery_indemnity')),
          '*:late_penalty,*:recovery_indemnity,DE:late_penalty,DE:recovery_indemnity,FR:late_penalty,FR:recovery_indemnity',
          'the Union, France and Germany state the statute of a late penalty and a recovery indemnity');
select ok((select value ->> 'text' from public.tax_reference
            where domain = 'exemption_text' and country = 'FR' and key = 'recovery_indemnity') like '%D441-5%',
          'France''s cites art. D441-5');

select * from finish();
rollback;
