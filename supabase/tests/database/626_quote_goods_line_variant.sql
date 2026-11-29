-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4544 (1027): a quote's goods line names the variant of an item that has active variants, as an invoice's goods line does; a variant
-- of another item or an inactive one is refused the same way; an item with none, and a line that sells no goods, need none; the clean line
-- keeps the variant it names (the quote converted to an invoice carries it). Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004544' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.clean(p_item int, p_variant int) returns jsonb language sql as $f$
  select public.customer_quote_line_clean(jsonb_build_object('description', 'Mug', 'quantity', '1', 'unit_price', '10', 'supply', 'goods',
    'unit', jsonb_build_object('code', 'piece', 'label', 'piece'), 'item_id', pg_temp.u(p_item)::text) ||
    case when p_variant is null then '{}'::jsonb else jsonb_build_object('variant_id', pg_temp.u(p_variant)::text) end, 0)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qv4544@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Variants 4544', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking) values
  (pg_temp.u(301), pg_temp.u(101), 'Mug with variants', 1000, true, 'piece', true, 'none'),
  (pg_temp.u(302), pg_temp.u(101), 'Plain mug', 1000, true, 'piece', true, 'none'),
  (pg_temp.u(303), pg_temp.u(101), 'Other mug', 1000, true, 'piece', true, 'none');
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(301), 'colour:red', true),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(301), 'colour:blue', false),
  (pg_temp.u(403), pg_temp.u(101), pg_temp.u(303), 'colour:green', true);

select is(pg_temp.clean(301, null) -> 'missing', '["line_0_variant"]'::jsonb, 'an item with active variants and no variant on the line is missing its variant');
select is(pg_temp.clean(301, 401) -> 'missing', '[]'::jsonb, 'a variant of that item is taken');
select is(pg_temp.clean(301, 401) -> 'line' ->> 'variant_id', pg_temp.u(401)::text, 'and the clean line keeps it, so the invoice made from the quote carries it');
select is(pg_temp.clean(301, 402) -> 'missing', '["line_0_variant"]'::jsonb, 'an inactive variant is refused');
select is(pg_temp.clean(301, 403) -> 'missing', '["line_0_variant"]'::jsonb, 'so is a variant of another item');
select is(pg_temp.clean(302, null) -> 'missing', '[]'::jsonb, 'an item that has no variant needs none');
select is(public.customer_quote_line_clean(jsonb_build_object('description', 'Coaching', 'quantity', '1', 'unit_price', '50', 'supply', 'general',
    'unit', jsonb_build_object('code', 'hour', 'label', 'hour')), 0) -> 'missing', '[]'::jsonb, 'a line that sells no goods needs none');
select is(public.customer_quote_line_clean(jsonb_build_object('description', 'Mug', 'quantity', '1', 'unit_price', '10', 'supply', 'goods',
    'unit', jsonb_build_object('code', 'piece', 'label', 'piece'), 'item_id', pg_temp.u(301)::text, 'variant_id', 'not-a-uuid'), 0) -> 'missing', '["line_0_variant"]'::jsonb,
  'a variant that is no identity is missing once, not twice');

select * from finish();
rollback;
