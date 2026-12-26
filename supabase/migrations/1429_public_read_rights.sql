-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Where the personal home of an installation is, everybody may read it.
--
-- 0565 gave this read right on three columns already. This file repeats it for
-- a server that lacks it: there the public directory could not be opened,
-- because the app asks for these columns first. Where the right is present,
-- nothing changes. No other right is given or taken.
grant select (personal_home_kind, personal_home_url, personal_home_key)
  on public.installation_identity to anon, authenticated;

select public.set_deskilo_schema_version(1429);
