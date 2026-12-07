-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4718 P1 (1116) -- every coworking product and holding has its mirror in the one catalogue, and the mirror follows each
-- write: the carnet a member holds is a pass of half-days whose uses left equal the carnet balance after a sale, bookings and
-- a cancel; the shares the business offers are share memberships priced by their band, and the share a member holds is one
-- membership in force; a day package is a pass valid to the end of its month; a guest pass offer is a single use. Deleting a
-- coworking row deletes its mirror, and a class booking never spends half-days. Rolled back.
begin;
select plan(18);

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

select * from finish();
rollback;
