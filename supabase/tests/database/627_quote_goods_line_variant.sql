-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4544 (1023): a quote's goods line names the variant of an item that has active variants, as an invoice's goods line does; a variant
-- of another item or an inactive one is refused the same way; an item with none, a line that sells no goods and an item of another
-- business need none (and the check says nothing about the other business's stock). Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004544' || lpad(n::text, 4, '0'))::uuid;
$$;
-- what the two questions about a variant say of one goods line (the line is the 1st): is the one it names right, is one still to choose
create function pg_temp.missing(p_ws int, p_item int, p_variant int) returns jsonb language sql as $f$
  select to_jsonb(public.catalogue_service_lines_missing(pg_temp.u(p_ws), t.lines, '[]'::jsonb)
                  || public.document_lines_variants_open(pg_temp.u(p_ws), t.lines))
    from (select jsonb_build_array(jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(p_item)::text) ||
      case when p_variant is null then '{}'::jsonb else jsonb_build_object('variant_id', pg_temp.u(p_variant)::text) end) as lines) t
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'qv4544@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values
  (pg_temp.u(101), 'Variants 4544', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1)),
  (pg_temp.u(102), 'Other 4544', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking) values
  (pg_temp.u(301), pg_temp.u(101), 'Mug with variants', 1000, true, 'piece', true, 'none'),
  (pg_temp.u(302), pg_temp.u(101), 'Plain mug', 1000, true, 'piece', true, 'none'),
  (pg_temp.u(303), pg_temp.u(101), 'Other mug', 1000, true, 'piece', true, 'none');
insert into public.item_variants (id, workspace_id, item_id, canonical, active) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(301), 'colour:red', true),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(301), 'colour:blue', false),
  (pg_temp.u(403), pg_temp.u(101), pg_temp.u(303), 'colour:green', true);

select is(pg_temp.missing(101, 301, null), '["line_1_variant"]'::jsonb, 'a goods item with active variants and no variant on the line is missing its variant');
select is(pg_temp.missing(101, 301, 401), '[]'::jsonb, 'a variant of that item is taken');
select is(pg_temp.missing(101, 301, 402), '["line_1_variant"]'::jsonb, 'an inactive variant is refused');
select is(pg_temp.missing(101, 301, 403), '["line_1_variant"]'::jsonb, 'so is a variant of another item');
select is(pg_temp.missing(101, 302, null), '[]'::jsonb, 'an item that has no variant needs none');
select is(pg_temp.missing(102, 301, null), '[]'::jsonb, 'an item of another business is not read: the check tells nothing of its stock');
select is(pg_temp.missing(102, 301, 401), '[]'::jsonb, 'nor does a variant of it');
select is(to_jsonb(public.catalogue_service_lines_missing(pg_temp.u(101), jsonb_build_array(jsonb_build_object('supply', 'general', 'description', 'Coaching')), '[]'::jsonb)),
  '[]'::jsonb, 'a line that sells no goods needs none');
select is(to_jsonb(public.catalogue_service_lines_missing(pg_temp.u(101), jsonb_build_array(jsonb_build_object('supply', 'goods', 'item_id', pg_temp.u(301)::text, 'variant_id', 'not-a-uuid')), '[]'::jsonb)),
  '[]'::jsonb, 'a variant that is no identity is for the shape check, not this one');
select is(pg_temp.missing(101, 301, null) || pg_temp.missing(101, 301, 401), '["line_1_variant"]'::jsonb, 'each line is named by its own place');

select * from finish();
rollback;
