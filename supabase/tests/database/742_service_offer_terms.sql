-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #2833 slice 2 (1142): a published service states the terms its price is compared by. The public card carries each
-- one the owner set and leaves out one not set; the table refuses a unit, a resource, a party or fees it cannot mean.
-- Rolled back.
begin;
select plan(8);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.card(p_name text) returns jsonb language sql stable as $f$
  select x from jsonb_array_elements(public.public_workspace_offer(pg_temp.u(101)) -> 'services') x
   where x ->> 'name' = p_name
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pub2833@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Public 2833', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.services (id, workspace_id, name, price_cents, active, is_public, offer_unit, offer_resource,
                             offer_party_size, offer_eligibility, offer_fees_cents) values
  (pg_temp.u(301), pg_temp.u(101), 'Day desk', 2500, true, true, 'day', 'desk', 1, 'anyone', 0);
insert into public.services (id, workspace_id, name, price_cents, active, is_public) values
  (pg_temp.u(302), pg_temp.u(101), 'Coffee', 200, true, true);

select is(pg_temp.card('Day desk') - array['name', 'category', 'duration_minutes', 'price_minor', 'currency', 'tax_treatment'],
          '{"unit": "day", "resource": "desk", "party_size": 1, "eligibility": "anyone", "fees_minor": 0}'::jsonb,
          'a service that states its terms publishes each one');
select ok(not (pg_temp.card('Coffee') ?| array['unit', 'resource', 'party_size', 'eligibility', 'fees_minor']),
          'one that states none publishes none, never a guess');

select throws_ok($$ update public.services set offer_unit = 'week' where id = pg_temp.u(302) $$, '23514', null,
                 'a unit is a session, a day or a month');
select throws_ok($$ update public.services set offer_resource = 'Big Room!' where id = pg_temp.u(302) $$, '23514', null,
                 'a resource is a short lower-case word');
select throws_ok($$ update public.services set offer_party_size = 0 where id = pg_temp.u(302) $$, '23514', null,
                 'a party is at least one person');
select throws_ok($$ update public.services set offer_party_size = 1001 where id = pg_temp.u(302) $$, '23514', null,
                 'and at most a thousand');
select throws_ok($$ update public.services set offer_fees_cents = -1 where id = pg_temp.u(302) $$, '23514', null,
                 'fees are never negative');
select lives_ok($$ update public.services set offer_unit = null, offer_fees_cents = null where id = pg_temp.u(301) $$,
                'a term can be taken back');

select * from finish();
rollback;
