-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release shows the two values among the settings by their key and goes on with 60 and 15 seconds)
--
-- How long an open form on the shared tablet waits for the person who opened it: two settings of the business.
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('kiosk.form_quiet_seconds', 'duration', '60'::jsonb, 15, 900, 'seconds', 'booking', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'FormPatience (#5852)', 'Seconds without a touch after which an open form on the shared tablet asks whether somebody is still there.'),
('kiosk.form_answer_seconds', 'duration', '15'::jsonb, 5, 120, 'seconds', 'booking', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'FormPatience (#5852)', 'Seconds the question on the shared tablet waits for an answer before the form closes with everything chosen in it. With a screen reader it waits as long as the form was quiet.')
on conflict (key) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1581);
