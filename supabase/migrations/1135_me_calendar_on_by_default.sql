-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one feature row re-defaulted; no stored choice moves)
--
-- #4735 -- the person's own calendar is on by default (owner, 9 December 2026). An installation whose platform owner
-- made no choice (installation_features, 1133) now offers it; one that switched it off keeps it off, and the platform
-- owner can still switch it off. personalShell is unchanged.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('meCalendar', null, true, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

select public.set_deskilo_schema_version(1135);
