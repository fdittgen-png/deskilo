-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4365 (G16, 0890): a shop is a kind of business of its own. It proposes no provider,
-- public page or scheduling; its profile has the digest of its content. What the profile holds is proved by the
-- first day of a shop (975). The type of shop and the weighed
-- goods are registry settings with their defaults. Rolled back.
begin;
select plan(8);

select is((select sort_order from public.business_kinds where code = 'shop'), 47, 'a shop sorts between freelancer and service');
select is((select count(*)::int from public.business_kinds k, jsonb_object_keys(k.feature_profile) key
            where k.code = 'shop' and key in ('onlinePayments', 'messagesHub', 'publicListings', 'seriesBooking')
              and (k.feature_profile ->> key)::boolean),
  0, 'a shop is proposed no provider, messages, public page or scheduling');
select is((select profile_digest from public.business_kinds where code = 'shop'),
  encode(sha256(convert_to((select feature_profile::text from public.business_kinds where code = 'shop'), 'UTF8')), 'hex'),
  'the digest is the sha256 of the profile');
select is((select count(*)::int from public.business_kinds where profile_digest = ''), 0, 'every kind has a digest');

select is((select default_value from public.setting_definitions where key = 'business.shop_type'), '"other"'::jsonb,
  'the type of shop is another shop until the owner chooses');
select is((select choices from public.setting_definitions where key = 'business.shop_type'),
  '["grocery","bakery","butcher","florist","corner_shop","wholesale","other"]'::jsonb, 'with the seven types');
select is((select default_value from public.setting_definitions where key = 'stock.weighed_goods'), 'false'::jsonb,
  'goods are counted in pieces until the owner says they are weighed');
select ok(not has_table_privilege('authenticated', 'public.business_kinds', 'update'), 'no client edits a profile');

select * from finish();
rollback;
