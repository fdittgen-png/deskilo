-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4718 P2b (1121) -- with useCatalogue on, a place booking spends from the one catalogue: beyond the share, the passes
-- counted in half-days, soonest-expiring first; a carnet's use is written in the catalogue and in its coworking row under
-- one id; a pass held only in the catalogue is spent there; a cancelled booking gives its uses back. Each sale (a carnet,
-- a day package, a guest pass) is held in the catalogue once, under the id its coworking row takes.
begin;
select plan(16);

create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  execute 'set local role authenticated';
end
$act$;
create or replace function pg_temp.ws() returns uuid language sql as $$ select current_setting('deskilo.uc.ws')::uuid $$;
create or replace function pg_temp.me() returns uuid language sql as $$ select current_setting('deskilo.uc.me')::uuid $$;
create or replace function pg_temp.at(p_day int, p_hour int) returns timestamptz language sql as $$
  select ((current_setting('deskilo.uc.base')::date + p_day)::timestamp + make_interval(hours => p_hour))
         at time zone 'Europe/Paris'
$$;
create or replace function pg_temp.book(p_day int) returns uuid language sql as $b$
  select public.create_reservation(pg_temp.ws(),
    (select id from public.seats where workspace_id = pg_temp.ws() order by name limit 1),
    null, pg_temp.at(p_day, 8), pg_temp.at(p_day, 12), false, null, null);
$b$;
create or replace function pg_temp.booking(p_day int) returns uuid language sql as $$
  select r.id from public.reservations r
   where r.member_id = pg_temp.me() and r.starts_at = pg_temp.at(p_day, 8) and r.status = 'reserved'
$$;
-- the half-days left on the holding that mirrors [p_table]/[p_id]
create or replace function pg_temp.left_on(p_table text, p_id text) returns int language sql as $$
  select e.sessions_left from public.session_entitlements e
   where e.workspace_id = pg_temp.ws() and e.legacy ->> 'table' = p_table and e.legacy ->> 'id' = p_id and e.state <> 'revoked'
$$;
create or replace function pg_temp.carnet(p_name text) returns text language sql as $$
  select c.id::text from public.member_credits c join public.credit_products p on p.id = c.product_id
   where c.member_id = pg_temp.me() and p.name = p_name
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000004718', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'catalogue-spender@deskilo.test', '', now(), now(), now());

select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select set_config('deskilo.uc.ws',
  public.create_workspace('One catalogue', 'FR', 'EUR', 'Europe/Paris', 'dev', false,
    '{"invoicing": true, "carnets": true, "guestPasses": true, "useCatalogue": true}'::jsonb)::text, true);
select public.apply_workspace_template(pg_temp.ws(), (select id from public.workspace_templates where key = 'tiny'));

reset role;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where name = 'One catalogue';
update public.workspaces
   set booking_rules = booking_rules || '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"half_day","work_start_minutes":480,"half_boundary_minutes":720,"work_end_minutes":1080,"advance_horizon_days":120}'
 where id = pg_temp.ws();
select set_config('deskilo.uc.me', (select id from public.members where workspace_id = pg_temp.ws()
   and user_id = '00000000-0000-4000-8000-000000004718')::text, true);
update public.members set subscription_pct = 0, overage_policy = 'blocked' where id = pg_temp.me();
-- the bookings fall in the next month, whatever today is, so one month holds them all
select set_config('deskilo.uc.base',
  (date_trunc('month', (now() at time zone 'Europe/Paris')::date) + make_interval(months => 1))::date::text, true);

-- 1-2. two carnets sold: each held once, under its row's id
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
insert into public.credit_products (workspace_id, name, half_days, price_cents)
values (pg_temp.ws(), 'Lasting', 3, 1500);
insert into public.credit_products (workspace_id, name, half_days, price_cents, validity_months)
values (pg_temp.ws(), 'Short', 2, 900, 3);
select public.sell_credit(pg_temp.ws(), pg_temp.me(), (select id from public.credit_products where name = 'Lasting' and workspace_id = pg_temp.ws()));
select public.sell_credit(pg_temp.ws(), pg_temp.me(), (select id from public.credit_products where name = 'Short' and workspace_id = pg_temp.ws()));
reset role;
select is((select count(*)::int from public.session_entitlements e
            where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'member_credits'), 2,
  'two carnets sold, two holdings: the sale and its mirror meet on one row each');
select is(pg_temp.left_on('member_credits', pg_temp.carnet('Lasting')), 3, 'the carnet is held with all its half-days');

-- 3-5. two bookings beyond the share: the carnet that expires first pays
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select pg_temp.book(2), pg_temp.book(3);
reset role;
select is(pg_temp.left_on('member_credits', pg_temp.carnet('Short')), 0, 'the carnet that expires first is spent first');
select is(pg_temp.left_on('member_credits', pg_temp.carnet('Lasting')), 3, 'the lasting one is kept');
select is((select count(*)::int from public.member_credit_uses c
            join public.session_entitlement_uses u on u.legacy ->> 'id' = c.id::text and u.state = 'used'
           where c.credit_id::text = pg_temp.carnet('Short') and c.released_at is null), 2,
  'each use of a carnet is one row in the catalogue and one in the carnet''s uses, under one id');

-- 6-7. a cancelled booking gives its half-day back
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select pg_temp.book(4);
reset role;
select is(pg_temp.left_on('member_credits', pg_temp.carnet('Lasting')), 2, 'then the lasting carnet pays');
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select public.cancel_reservation(pg_temp.booking(4));
reset role;
select is(pg_temp.left_on('member_credits', pg_temp.carnet('Lasting')), 3, 'cancelling gives its half-day back');

-- 8-10. a pass held only in the catalogue pays once the carnets are spent, and is given back the same way
select public.use_catalogue_put_holding(pg_temp.ws(), pg_temp.me(),
  (select e.product_id from public.session_entitlements e
    where e.legacy ->> 'table' = 'member_credits' and e.legacy ->> 'id' = pg_temp.carnet('Lasting')),
  '{"table": "p2b_probe", "id": "granted"}'::jsonb, 1,
  -- from the first of that month: on the last day of a month the carnets start on the day before it, and with one start for both
  -- chance would say which is spent first
  current_setting('deskilo.uc.base')::date, null);
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select pg_temp.book(5), pg_temp.book(6), pg_temp.book(7), pg_temp.book(8);
reset role;
select is(pg_temp.left_on('p2b_probe', 'granted'), 0, 'past the carnets, the pass held in the catalogue pays');
select ok(exists (select 1 from public.session_entitlement_uses u
                   where u.reservation_id = pg_temp.booking(8) and u.legacy is null and u.state = 'used'),
  'its use is the catalogue''s alone');
-- a member's rule: an owner without a plan has no allowance to use up (966)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000004719', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'catalogue-owner@deskilo.test', '', now(), now(), now());
insert into public.members (workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.ws(), '00000000-0000-4000-8000-000000004719', true, true, 'active');
update public.members set is_owner = false, is_admin = true where id = pg_temp.me();
update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb)
       || '{"admin": ["makeReservations"], "member": ["makeReservations"]}'
 where id = pg_temp.ws();
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select throws_ok($$ select pg_temp.book(9) $$, 'half-day quota exceeded — request additional half-days',
  'with nothing left, the booking is refused as before');
select public.cancel_reservation(pg_temp.booking(8));
reset role;
select is(pg_temp.left_on('p2b_probe', 'granted'), 1, 'its cancelled booking gives the half-day back to the pass');

-- 12. the share covers the bookings again: every use goes back
update public.members set is_owner = true where id = pg_temp.me();
update public.members set subscription_pct = 100 where id = pg_temp.me();
select is((select count(*)::int from public.session_entitlement_uses u
             join public.reservations r on r.id = u.reservation_id
            where r.member_id = pg_temp.me() and u.state = 'used'), 0,
  'a share that covers the bookings gives every use back');

-- 13-14. a day package bought: held once, under its extension's id
update public.members set overage_policy = 'package' where id = pg_temp.me();
insert into public.packages (workspace_id, name, days, price_cents, active) values (pg_temp.ws(), 'Two days', 2, 4000, true);
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select set_config('deskilo.uc.ext',
  public.buy_package(pg_temp.ws(), (select id from public.packages where workspace_id = pg_temp.ws() and name = 'Two days'))::text, true);
reset role;
select is((select count(*)::int from public.session_entitlements e
            where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'quota_extensions'), 1,
  'a package bought is held once');
select is(pg_temp.left_on('quota_extensions', current_setting('deskilo.uc.ext')), 4, 'under its extension''s id, four half-days');

-- 15-16. a guest pass sold (a free one: no invoice to issue): held once, under the pass's id
select pg_temp.act_as('00000000-0000-4000-8000-000000004718');
select set_config('deskilo.uc.pass', (public.sell_guest_pass(pg_temp.ws(),
  public.save_guest_pass_offer(pg_temp.ws(), null, 'Free day', 'day', 0, null, true),
  '{"first_name": "Gina", "last_name": "Guest"}'::jsonb,
  (select id from public.seats where workspace_id = pg_temp.ws() order by name offset 1 limit 1),
  pg_temp.at(10, 8), pg_temp.at(10, 12), '00000000-0000-4000-8000-00000000472a'::uuid) ->> 'pass_id'), true);
reset role;
select is((select count(*)::int from public.session_entitlements e
            where e.workspace_id = pg_temp.ws() and e.legacy ->> 'table' = 'guest_passes'), 1, 'a guest pass sold is held once');
select ok(pg_temp.left_on('guest_passes', current_setting('deskilo.uc.pass')) is not null, 'under the pass''s id');

select * from finish();
rollback;
