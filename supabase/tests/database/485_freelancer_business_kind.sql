-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4168 (A1, 0834): a freelancer is a kind of business of its own, and a kind's
-- profile has a version and a digest. The freelancer does not propose a provider,
-- messages, a public page, stock or anything a studio schedules. A profile's digest
-- follows its content and its version rises with a change (never with a no-op), so a
-- proposal that named an earlier version is known to be out of date. What the profile
-- holds is proved by the first day of a freelancer (975). Rolled back.
begin;
select plan(8);

select is((select count(*)::int from public.business_kinds k, jsonb_object_keys(k.feature_profile) key
            where k.code = 'freelancer' and key in ('onlinePayments', 'messagesHub', 'publicListings', 'stockManagement', 'seriesBooking')),
  0, 'a freelancer is proposed no provider, messages, public page, stock or scheduling');
select is((select sort_order from public.business_kinds where code = 'freelancer'), 45, 'a freelancer sorts between salon and service');
select is((select profile_digest from public.business_kinds where code = 'freelancer'),
  encode(sha256(convert_to((select feature_profile::text from public.business_kinds where code = 'freelancer'), 'UTF8')), 'hex'),
  'the digest is the sha256 of the profile');
select is((select count(*)::int from public.business_kinds where profile_digest = ''), 0, 'every kind has a digest');

create temp table before_change as select profile_version v, profile_digest d from public.business_kinds where code = 'coworking';
update public.business_kinds set feature_profile = feature_profile where code = 'coworking';
select is((select profile_version from public.business_kinds where code = 'coworking'), (select v from before_change), 'a write that changes nothing does not raise the version');
update public.business_kinds set feature_profile = '{"placeBooking": false, "services": true}'::jsonb where code = 'coworking';
select is((select profile_version from public.business_kinds where code = 'coworking'), (select v + 1 from before_change), 'a changed profile is the next version');
select isnt((select profile_digest from public.business_kinds where code = 'coworking'), (select d from before_change),
  'and has the digest of its new content');

select ok(not has_table_privilege('authenticated', 'public.business_kinds', 'update'), 'no client edits a profile or its version');

select * from finish();
rollback;
