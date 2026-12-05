-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four more words a business may rename; an app of the last release offers the words it knows and renders the rest as
-- before)
--
-- #3641 (studio S12, PR 2): a business names its sessions in its own words. The wording editor gains the sessions
-- surface: what is given (a class, an appointment) and who gives it (a teacher, a therapist, a stylist). The business
-- kind supplies the default word in the app; the business's own word, allowed here, wins over it.

-- restates 0260
create or replace function public.lexicon_allowed_keys()
returns table(key text, placeholders text[])
language sql stable as $fn$
  select * from (values
    -- the plan legend
    ('legendFree','{}'::text[]),('legendReserved','{}'::text[]),
    ('legendOccupied','{}'::text[]),('legendMine','{}'::text[]),
    ('legendBlocked','{}'::text[]),('legendClosed','{}'::text[]),
    -- #1597: the simple profile's one word for blocked AND closed
    ('legendUnavailable','{}'::text[]),
    ('reserveClosedShort','{}'::text[]),
    -- what a space is made of
    ('spaceKindSeat','{}'::text[]),('spaceKindDesk','{}'::text[]),
    ('spaceKindOffice','{}'::text[]),('spaceKindLevel','{}'::text[]),
    ('levelDetail','{}'::text[]),('deskDetail','{}'::text[]),
    -- the shell's destinations
    ('tabPlan','{}'::text[]),('tabCalendar','{}'::text[]),
    ('tabEvents','{}'::text[]),('tabMoney','{}'::text[]),
    ('directoryTitle','{}'::text[]),('messagesTitle','{}'::text[]),
    -- reserving
    ('shellReserveButton','{}'::text[]),('planReserveButton','{}'::text[]),
    ('levelReserveButton','{}'::text[]),
    ('planMorningChip','{}'::text[]),('planAfternoonChip','{}'::text[]),
    ('planFromLabel','{}'::text[]),('planDurationLabel','{}'::text[]),
    ('planBookForLabel','{}'::text[]),('planCheckInTitle','{}'::text[]),
    ('planCheckInButton','{}'::text[]),
    ('reserveMonthView','{}'::text[]),('reserveDayView','{}'::text[]),
    ('reserveWeekView','{}'::text[]),('reserveFullDayChip','{}'::text[]),
    -- #3641: the sessions, what is given and who gives it
    ('sessionBookingTitle','{}'::text[]),('sessionTimetableService','{}'::text[]),
    ('sessionPractitionersTitle','{}'::text[]),('sessionTimetablePractitioner','{}'::text[])
  ) as t(key, placeholders);
$fn$;
revoke execute on function public.lexicon_allowed_keys() from public, anon;
grant  execute on function public.lexicon_allowed_keys() to authenticated;

-- a template carries the four words like the others
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.lexicon.{locale}.sessionBookingTitle', '{"entity":"lexicon","type":"text","portability":"literal","absent":"inherit","process":"operations"}'),
('workspace.lexicon.{locale}.sessionPractitionersTitle', '{"entity":"lexicon","type":"text","portability":"literal","absent":"inherit","process":"operations"}'),
('workspace.lexicon.{locale}.sessionTimetablePractitioner', '{"entity":"lexicon","type":"text","portability":"literal","absent":"inherit","process":"operations"}'),
('workspace.lexicon.{locale}.sessionTimetableService', '{"entity":"lexicon","type":"text","portability":"literal","absent":"inherit","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1091);
