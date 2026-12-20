-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one registry row re-parented, one template field row without its dependency, and an explicit kioskMode false
-- written for each business whose places are off, so the terminal's current setting is kept; no table, no function)
--
-- The terminal (kioskMode) no longer hangs under place booking: it is ready when places or sessions are on, and the
-- app shows the place plan, the door check-in for sessions, or both. A business whose terminal is on today has place
-- booking on (it was the parent), so its terminal stays effective exactly as before. A studio with places off can now
-- switch the terminal on and check people in at the door with session_check_in_door_v1, which never read this flag.
-- The kiosk children (badges, member photos, device enrolment) keep kioskMode as their parent and follow it.

-- The terminal's current setting is kept for every workspace. Until now a business with places off had its terminal
-- off through the parent, whatever its own flag said. An absent flag stays off after the re-parenting (an unchosen
-- feature is on only when it is a core one, which the terminal is not), but a stored true would come back on without
-- anyone choosing it. So before the registry changes each such workspace gets an explicit kioskMode false: a studio
-- turns its terminal on only by an admin's choice in Features. The stored true is overwritten on purpose; kept, it
-- would come on with the re-parenting. Businesses with places on are not touched: their terminal is as it was.
-- Writing the flag, rather than changing the registry's default, leaves every other business exactly as it is.
update public.workspaces w
   set feature_flags = coalesce(w.feature_flags, '{}'::jsonb) || '{"kioskMode": false}'::jsonb
 where not public.feature_effective(w.id, 'placeBooking')
   and (coalesce(w.feature_flags, '{}'::jsonb) -> 'kioskMode') is distinct from 'false'::jsonb;

-- The registry's parent is null: feature_effective(ws, 'kioskMode') no longer asks for placeBooking.
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('kioskMode', null, true, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- A configuration file carrying kioskMode without placeBooking is no longer refused for a missing dependency.
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.kioskMode', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1233);
