-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4522 (1060, FIN-15 PR b item 8): a supplier's days are a profile too. A supplier written with days and no profile gets its
-- business's built-in net_<days> profile, made once and shared; another business has its own. New days move a supplier that is on
-- a net_ profile to the matching one, and never move a profile a person chose. supplier_payment_term_days reads the profile
-- first, then the days, under its rights. After the migration no supplier states days without a profile, and the backfill run
-- again writes nothing. Rolled back.
begin;
select plan(14);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004523' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.profile_of(n int) returns text language sql as $f$
  select coalesce(p.code, 'none') from public.suppliers s left join public.payment_term_profiles p on p.id = s.payment_term_profile_id
   where s.id = pg_temp.u(n)
$f$;
create function pg_temp.days(p_user int, p_supplier int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.supplier_payment_term_days(%L)::text', pg_temp.u(p_supplier)))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the owner (1) of a business (101), a stranger (2), another business (102)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'terms4523-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Buyer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Other buyer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active');

-- ── days and no profile take net_<days> ──
insert into public.suppliers (id, workspace_id, supplier_number, name, payment_term_days) values
  (pg_temp.u(301), pg_temp.u(101), 'S-1', 'Paper Co', 30),
  (pg_temp.u(302), pg_temp.u(101), 'S-2', 'Ink Co', 30),
  (pg_temp.u(303), pg_temp.u(101), 'S-3', 'Desk Co', 45),
  (pg_temp.u(304), pg_temp.u(102), 'S-1', 'Paper Co', 30),
  (pg_temp.u(305), pg_temp.u(101), 'S-5', 'Coffee Co', null);
select is(pg_temp.profile_of(301), 'net_30', 'a supplier with 30 days and no profile takes its business''s net_30');
select is((select payment_term_profile_id from public.suppliers where id = pg_temp.u(302)),
          (select payment_term_profile_id from public.suppliers where id = pg_temp.u(301)), 'two suppliers of 30 days share it');
select is((select string_agg(code || ':' || due_days || ':' || built_in || ':' || end_of_month || ':' || (discount_percent is null), ',' order by code)
             from public.payment_term_profiles where workspace_id = pg_temp.u(101) and code like 'net\_%'),
          'net_30:30:true:false:true,net_45:45:true:false:true', 'one built-in profile per distinct days: due after them, nothing else');
select isnt((select payment_term_profile_id from public.suppliers where id = pg_temp.u(304)),
            (select payment_term_profile_id from public.suppliers where id = pg_temp.u(301)), 'another business has its own net_30');
select is(pg_temp.profile_of(305), 'none', 'a supplier that states no days has no profile');
select is(public.payment_term_net_profile(pg_temp.u(101), null), null, 'no days, no profile');

-- ── new days follow on a net_ profile; a chosen profile stays ──
update public.suppliers set payment_term_days = 60 where id = pg_temp.u(301);
select is(pg_temp.profile_of(301), 'net_60', 'new days move a supplier on a net_ profile to the matching one');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, end_of_month)
values (pg_temp.u(401), pg_temp.u(101), 'p_monthly', 'Monthly', 30, true);
update public.suppliers set payment_term_profile_id = pg_temp.u(401) where id = pg_temp.u(302);
update public.suppliers set payment_term_days = 15 where id = pg_temp.u(302);
select is(pg_temp.profile_of(302), 'p_monthly', 'new days never move a profile a person chose');

-- ── the reader ──
update public.payment_term_profiles set due_days = 90 where id = pg_temp.u(401);
select is(pg_temp.days(1, 302), '90', 'the reader reads the supplier''s profile first');
select is(pg_temp.days(1, 301) || ' ' || pg_temp.days(1, 305), '60 null', 'its days through net_60, and null for a supplier that states none');
select is(pg_temp.days(2, 301), 'null', 'a stranger reads nothing');

-- ── after the migration ──
select is((select count(*)::int from public.suppliers where payment_term_days is not null and payment_term_profile_id is null), 0,
          'no supplier states days without a profile');
with again as (
  update public.suppliers s set payment_term_profile_id = public.payment_term_net_profile(s.workspace_id, s.payment_term_days)
   where s.payment_term_days is not null and s.payment_term_profile_id is null returning 1)
select is((select count(*)::int from again), 0, 'the backfill run again writes nothing');
select ok(exists (select 1 from pg_trigger where tgname = 'suppliers_payment_term_profile_follow' and not tgisinternal),
          'every writer of a supplier is followed by the trigger');

select * from finish();
rollback;
