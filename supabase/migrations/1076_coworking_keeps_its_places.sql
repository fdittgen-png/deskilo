-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one row of business_kinds: coworking's profile; no workspace row changes)
--
-- #4619 -- the coworking kind proposes place booking on. A business that left coworking for a kind without places, and
-- comes back, gets its floor plan, Reserve and the desk grid back: switching back proposes place booking on instead of no
-- change. Plans, reservations and levels never moved; only the view was off. The profile's digest and version follow
-- (business_kinds_profile_version), so a review made against the old profile is asked again.
update public.business_kinds
   set feature_profile = feature_profile || '{"placeBooking": true}'::jsonb
 where code = 'coworking';

select public.set_deskilo_schema_version(1076);
