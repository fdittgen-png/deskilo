-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4718 P1 (1116) -- every coworking product and holding has its mirror in the one catalogue, and the mirror follows each
-- write: the carnet a member holds is a pass of half-days whose uses left equal the carnet balance after a sale, bookings and
-- a cancel; the shares the business offers are share memberships priced by their band, and the share a member holds is one
-- membership in force; a day package is a pass valid to the end of its month; a guest pass offer is a single use. Deleting a
-- coworking row deletes its mirror, and a class booking never spends half-days. Rolled back.
begin;
select plan(22);

create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  execute 'set local role authenticated';
end
$act$;
create or replace function pg_temp.ws() returns uuid language sql stable as $$ select current_setting('t.ws')::uuid $$;
create or replace function pg_temp.me() returns uuid language sql stable as $$ select current_setting('t.me')::uuid $$;
create or replace function pg_temp.book(p_day int) returns uuid language sql as $b$
  select public.create_reservation(pg_temp.ws(),
    (select id from public.seats where workspace_id = pg_temp.ws() order by name limit 1), null,
    ((current_setting('t.base')::date + p_day)::timestamp + time '08:00') at time zone 'Europe/Paris',
    ((current_setting('t.base')::date + p_day)::timestamp + time '12:00') at time zone 'Europe/Paris',
    false, null, null);
$b$;
-- the carnet balance and its mirror, side by side
create or replace function pg_temp.both() returns text language sql stable security definer as $b$
  select public.member_credit_balance_of(pg_temp.me()) || '|' || coalesce((select sum(e.sessions_left)
    from public.session_entitlements e
   where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'member_credits' and e.state = 'active'), 0)
$b$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000000047181', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'catalogue-4718@deskilo.test', '', now(), now(), now());

select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
select set_config('t.ws', public.create_workspace('Catalogue 4718', 'FR', 'EUR', 'Europe/Paris', 'dev', false,
  '{"invoicing": true, "carnets": true}'::jsonb)::text, true);
select public.apply_workspace_template(pg_temp.ws(), (select id from public.workspace_templates where key = 'tiny'));

reset role;
update public.workspaces
   set booking_rules = booking_rules || '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"half_day","work_start_minutes":480,"half_boundary_minutes":720,"work_end_minutes":1080,"advance_horizon_days":120}',
       subscription_levels = '{"enabled_presets": [50, 100], "extra_levels": [], "allow_custom": false}'
 where id = pg_temp.ws();
delete from public.fee_bands where workspace_id = pg_temp.ws();
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (pg_temp.ws(), 0, 50, 9000, 0), (pg_temp.ws(), 50, 100, 15000, 0);
update public.workspaces set subscription_levels = subscription_levels where id = pg_temp.ws();
select set_config('t.me', (select id from public.members where workspace_id = pg_temp.ws()
  and user_id = '00000000-0000-4000-8000-000000047181')::text, true);
update public.members set subscription_pct = 0, overage_policy = 'blocked' where id = pg_temp.me();
select set_config('t.base', ((now() at time zone 'Europe/Paris')::date)::text, true);

-- ── the offers ──
select is((select string_agg(p.share_pct || ':' || p.price_minor || ':' || p.fee_rule || ':' || p.unit, ',' order by p.share_pct)
             from public.session_entitlement_products p
            where p.workspace_id = pg_temp.ws() and p.kind = 'membership' and p.legacy ->> 'table' = 'subscription_levels'
              and p.active),
          '50:9000:share_band:half_day,100:15000:share_band:half_day',
          'each share the business offers is a membership of half-days, priced by its band; a share no longer offered is not');

select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
insert into public.credit_products (workspace_id, name, half_days, price_cents, validity_months)
values (pg_temp.ws(), 'Carnet 3', 3, 1500, 6);
reset role;
insert into public.packages (workspace_id, name, days, price_cents) values (pg_temp.ws(), '5-day pack', 5, 4000);
insert into public.guest_pass_offers (workspace_id, name, unit, price_cents) values (pg_temp.ws(), 'Day guest', 'day', 2500);
select is((select string_agg(p.legacy ->> 'table' || ':' || p.kind || ':' || p.unit || ':' || coalesce(p.sessions::text, '-')
                             || ':' || p.validity_rule || ':' || p.price_minor, ',' order by p.legacy ->> 'table')
             from public.session_entitlement_products p
            where p.workspace_id = pg_temp.ws() and p.legacy ->> 'table' in ('credit_products', 'packages', 'guest_pass_offers')),
          'credit_products:session_pass:half_day:3:months:1500,guest_pass_offers:single_session:day:1:none:2500,packages:session_pass:half_day:10:calendar_month:4000',
          'a carnet is a pass of its half-days, a day package a pass of its half-days to the month''s end, a guest pass a single use');
update public.credit_products set price_cents = 1800 where workspace_id = pg_temp.ws();
select is((select price_minor from public.session_entitlement_products
            where workspace_id = pg_temp.ws() and legacy ->> 'table' = 'credit_products'), 1800::bigint,
          'a changed carnet changes its entry');

-- ── a carnet held, spent and given back ──
select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
select public.sell_credit(pg_temp.ws(), pg_temp.me(), (select id from public.credit_products where workspace_id = pg_temp.ws()));
reset role;
select is(pg_temp.both(), '3|3', 'a carnet sold is a pass with its three half-days');
select ok((select e.valid_until is not null and e.unit = 'half_day' and e.source_kind = 'migrated'
             from public.session_entitlements e where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'member_credits'),
          'valid to the day before the carnet expires, counted in half-days');
select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
select pg_temp.book(12), pg_temp.book(13);
reset role;
select is(pg_temp.both(), '1|1', 'two half-days booked beyond the share spend the carnet and its pass alike');
select is((select count(*)::int from public.session_entitlement_uses u
            where u.workspace_id = pg_temp.ws() and u.reservation_id is not null and u.state = 'used' and u.units = 1), 2,
          'each booking is a use of the pass, on its reservation');
select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
select public.cancel_reservation((select id from public.reservations where member_id = pg_temp.me() and status = 'reserved'
                                   order by starts_at limit 1));
reset role;
select is(pg_temp.both(), '2|2', 'a cancelled booking gives the half-day back to both');
select is((select count(*)::int from public.session_entitlement_uses u
            where u.workspace_id = pg_temp.ws() and u.state = 'given_back'), 1, 'and its use is given back');

-- ── a package's month, a guest pass, a share ──
insert into public.quota_extensions (workspace_id, member_id, period, half_days)
values (pg_temp.ws(), pg_temp.me(), to_char(now() at time zone 'Europe/Paris', 'YYYY-MM'), 10);
select is((select e.sessions_left || ':' || to_char(e.valid_until + 1, 'DD') from public.session_entitlements e
            where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'quota_extensions'), '10:01',
          'a day package bought is ten half-days valid to the end of its month');
update public.members set subscription_pct = 50 where id = pg_temp.me();
update public.members set subscription_pct = 100 where id = pg_temp.me();
select is((select string_agg(e.product ->> 'name', ',') from public.session_entitlements e
            where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'members' and e.state = 'active'), '100 %',
          'the share a member holds is one membership in force');
select ok(exists (select 1 from public.session_entitlements e where e.member_id = pg_temp.me()
                   and e.legacy ->> 'table' = 'members' and e.state = 'revoked' and e.product ->> 'name' = '50 %'),
          'a changed share ends the old one');
select pg_temp.act_as('00000000-0000-4000-8000-000000047181');
-- the share now covers the bookings, so the carnet has its half-days back: the reader follows the carnet balance
select is(public.use_catalogue_balance_v1(pg_temp.ws(), pg_temp.me()) -> 'left' ->> 'half_day',
          (public.member_credit_balance(pg_temp.me()) + 10)::text,
          'what the person holds reads back per unit: the carnet''s balance and the package''s ten');
select is(jsonb_array_length(public.use_catalogue_balance_v1(pg_temp.ws(), pg_temp.me()) -> 'memberships'), 1,
          'and the membership in force');

-- ── what never happens ──
select ok(not exists (select 1 from public.session_entitlements e where e.member_id = pg_temp.me() and e.unit = 'session'),
          'a class booking finds no session to spend here: the half-days are not sessions');
select throws_ok(
  format($$ select public.use_catalogue_balance_v1(%L, %L) $$, pg_temp.ws(), gen_random_uuid()), 'DKO03', null,
  'the reader answers only for a person of the business');
reset role;
delete from public.quota_extensions where member_id = pg_temp.me();
select ok(not exists (select 1 from public.session_entitlements e
                       where e.member_id = pg_temp.me() and e.legacy ->> 'table' = 'quota_extensions'),
          'a deleted extension deletes its mirror');
-- a member row deleted (the sample data cleared) is not held back by its mirrors
select lives_ok(format($$ delete from public.member_credit_uses where credit_id in
                          (select id from public.member_credits where member_id = %L);
                          delete from public.member_credits where member_id = %L $$, pg_temp.me(), pg_temp.me()),
                'deleting the carnet deletes its pass and its uses');

-- ── the upgrade: what a business held before 1116 is mirrored by its backfill, the odd rows too ──
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, subscription_levels)
values ('00000000-0000-4000-8000-000047180101', 'Before 4718', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000000047181',
        '{"invoicing": true, "carnets": true}', '{"enabled_presets": [30, "abc", 0, 150], "extra_levels": [], "allow_custom": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, subscription_pct) values
  ('00000000-0000-4000-8000-000047180201', '00000000-0000-4000-8000-000047180101', '00000000-0000-4000-8000-000000047181',
   true, true, 'active', '2026-01-01', 40);
insert into public.credit_products (id, workspace_id, name, half_days, price_cents, validity_months) values
  ('00000000-0000-4000-8000-000047180301', '00000000-0000-4000-8000-000047180101', 'Forever 10', 10, 5000, null),
  ('00000000-0000-4000-8000-000047180302', '00000000-0000-4000-8000-000047180101', 'Six months 20', 20, 8000, 6);
insert into public.member_credits (workspace_id, member_id, product_id, half_days, source, expires_at) values
  ('00000000-0000-4000-8000-000047180101', '00000000-0000-4000-8000-000047180201', '00000000-0000-4000-8000-000047180301',
   10, 'carnet', null),
  ('00000000-0000-4000-8000-000047180101', '00000000-0000-4000-8000-000047180201', null, 3, 'gift', now() + interval '30 days');
-- the business as it stood before 1116: no mirror at all
delete from public.session_entitlement_uses where workspace_id = '00000000-0000-4000-8000-000047180101';
delete from public.session_entitlements where workspace_id = '00000000-0000-4000-8000-000047180101';
delete from public.session_entitlement_products where workspace_id = '00000000-0000-4000-8000-000047180101';
-- BEGIN UPGRADE 1116_use_catalogue.sql
do $backfill$
declare
  r record;
begin
  for r in select w.id, w.subscription_levels from public.workspaces w where w.subscription_levels is not null loop
    perform public.use_catalogue_put_levels(r.id, r.subscription_levels);
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.credit_products x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'credit_products', 'id', r.id::text),
      public.use_catalogue_product_row('credit_products', r.j));
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.packages x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'packages', 'id', r.id::text),
      public.use_catalogue_product_row('packages', r.j));
  end loop;
  for r in select x.workspace_id, x.id, to_jsonb(x) j from public.guest_pass_offers x loop
    perform public.use_catalogue_put_product(r.workspace_id, jsonb_build_object('table', 'guest_pass_offers', 'id', r.id::text),
      public.use_catalogue_product_row('guest_pass_offers', r.j));
  end loop;
  for r in select x.id from public.member_credits x loop
    perform public.use_catalogue_put_credit(r.id);
  end loop;
  perform public.use_catalogue_put_credit_use(x) from public.member_credit_uses x;
  perform public.use_catalogue_put_credit(x.id) from public.member_credits x;
  perform public.use_catalogue_put_extension(x) from public.quota_extensions x;
  perform public.use_catalogue_put_guest_pass(x) from public.guest_passes x;
  for r in select * from public.members where coalesce(subscription_pct, 0) > 0 and status = 'active' loop
    perform public.use_catalogue_put_holding(r.workspace_id, r.id,
      public.use_catalogue_share_product(r.workspace_id, r.subscription_pct::int),
      jsonb_build_object('table', 'members', 'id', r.id::text), null, coalesce(r.joined_at::date, public.workspace_today(r.workspace_id)), null);
  end loop;
end
$backfill$;
-- END UPGRADE
select is((select string_agg(p.name || ':' || p.validity_rule || ':' || p.sessions, ',' order by p.name)
             from public.session_entitlement_products p
            where p.workspace_id = '00000000-0000-4000-8000-000047180101' and p.legacy ->> 'table' = 'credit_products'
              and p.legacy ->> 'id' not like 'source:%'),
          'Forever 10:none:10,Six months 20:months:20', 'every carnet offered is an entry, one that never expires without end');
select is((select string_agg(p.share_pct::text, ',' order by p.share_pct) from public.session_entitlement_products p
            where p.workspace_id = '00000000-0000-4000-8000-000047180101' and p.legacy ->> 'table' = 'subscription_levels'),
          '30,40', 'the share offered and the share a member holds are memberships; a level that is no share is skipped');
select is(public.member_credit_balance_of('00000000-0000-4000-8000-000047180201')::bigint,
          (select sum(e.sessions_left) from public.session_entitlements e
            where e.member_id = '00000000-0000-4000-8000-000047180201' and e.legacy ->> 'table' = 'member_credits'
              and e.state = 'active'),
          'nothing held is lost: the carnets and the gift sold without a product add up to the carnet balance');
select ok(exists (select 1 from public.session_entitlements e
                   where e.member_id = '00000000-0000-4000-8000-000047180201' and e.legacy ->> 'table' = 'members'
                     and e.state = 'active' and e.product ->> 'name' = '40 %'),
          'the share the member holds is their membership in force');

select * from finish();
rollback;
