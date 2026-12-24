-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- What a business sets for its calendars: the hours and days shown, the step an entry moves by, the first view, what a
-- colour stands for, and whether entries are changed on the calendar itself.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('calendar.ask_before', 'enum', '"others"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["never","others","always"]'::jsonb, 'the calendar boards', 'Whether the calendar asks before an entry is moved by hand: never; others, when it concerns people besides the one who moves it; always. Every move can be taken back.'),
('calendar.colour', 'enum', '"what"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["what","who","where"]'::jsonb, 'the calendar boards', 'What a colour on the calendar stands for: what (the class, the kind of place), who (the teacher, the person who booked) or where (the room, the place). The words of an entry always say it too.'),
('calendar.density', 'enum', '"roomy"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["roomy","compact"]'::jsonb, 'the calendar boards', 'How much room an hour takes on the calendar; compact shows more of the day at once.'),
('calendar.edit_on_board', 'bool', 'true'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, null, 'the calendar boards', 'Whether entries are moved and made longer on the calendar itself. Off, an entry is opened to be changed.'),
('calendar.hours', 'enum', '"opening"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["opening","day"]'::jsonb, 'the calendar boards', 'The hours a day shows: opening, the opening hours with one hour before and after; day, midnight to midnight. An entry outside them always widens the day.'),
('calendar.new_minutes', 'int', '60'::jsonb, 15, 480, 'minutes', 'calendar', array['workspace'], 'workspaceSettings', null, true, null, 'the calendar boards', 'How long an entry is when it is made with one tap on a free time.'),
('calendar.step_minutes', 'int', '15'::jsonb, 5, 60, 'minutes', 'calendar', array['workspace'], 'workspaceSettings', null, true, null, 'the calendar boards', 'The minutes an entry jumps by while it is moved or made longer. The booking grid of the business wins where it is coarser.'),
('calendar.view_narrow', 'enum', '"day"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["day","three_days","week","month"]'::jsonb, 'the calendar boards', 'What the calendar opens with on a phone. Everybody can switch.'),
('calendar.view_wide', 'enum', '"week"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["day","three_days","week","month"]'::jsonb, 'the calendar boards', 'What the calendar opens with on a wide screen. Everybody can switch.'),
('calendar.weekdays', 'enum', '"all"'::jsonb, null, null, '', 'calendar', array['workspace'], 'workspaceSettings', null, true, '["all","open"]'::jsonb, 'the calendar boards', 'Which days a week shows: all seven, or only those the business is open on. A single day shows any day.')
on conflict (key) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1353);
