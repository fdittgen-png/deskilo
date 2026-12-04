-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4619 (1076): the coworking kind proposes place booking on, so switching back to it restores the places; its profile's
-- digest and version follow the profile, so a review made against the old one is asked again. No workspace row changes.
-- Rolled back.
begin;
select plan(3);
select is((select feature_profile ->> 'placeBooking' from public.business_kinds where code = 'coworking'), 'true',
  'coworking proposes place booking on');
select is((select profile_digest from public.business_kinds where code = 'coworking'),
  (select encode(sha256(convert_to(feature_profile::text, 'UTF8')), 'hex') from public.business_kinds where code = 'coworking'),
  'its digest is the profile''s');
select ok((select profile_version from public.business_kinds where code = 'coworking') >= 2,
  'and its version moved past the empty profile''s');
select * from finish();
rollback;
