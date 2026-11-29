-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4547 (1022): the public page carries the business's public services, never its products: an item whose stock is
-- managed stays off the page whatever its public switch says, and comes on when its stock is no longer managed. Rolled
-- back.
begin;
select plan(3);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.page() returns text language sql stable as $f$
  select coalesce(string_agg(x ->> 'name', ',' order by x ->> 'name'), '')
    from jsonb_array_elements(public.public_workspace_offer(pg_temp.u(101)) -> 'services') x
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pub4547@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Public 4547', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.services (id, workspace_id, name, price_cents, active, is_public, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 6000, true, true, false),
  (pg_temp.u(302), pg_temp.u(101), 'Massage oil', 1500, true, true, true),
  (pg_temp.u(303), pg_temp.u(101), 'Yoga class', 2000, true, true, false);

select is(pg_temp.page(), 'Massage,Yoga class', 'the public page carries the services');
select is(position('Massage oil' in pg_temp.page()), 0, 'and not a product, though it is public');
update public.services set stockable = false where id = pg_temp.u(302);
select is(pg_temp.page(), 'Massage,Massage oil,Yoga class', 'an item whose stock is no longer managed is a service again');

select * from finish();
rollback;
