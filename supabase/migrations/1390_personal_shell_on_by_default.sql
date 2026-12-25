-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row re-defaulted; no stored choice moves)
--
-- Whoever opens the app opens the new Me: Today, Calendar, My places, Messages and Discover. An installation whose platform
-- owner made no choice (installation_features) now serves it; one that switched it off keeps the four tabs it knows, and
-- the platform owner can still switch it off.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('personalShell', null, true, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

select public.set_deskilo_schema_version(1390);
