-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lexicon_allowed_keys()
 RETURNS TABLE(key text, placeholders text[])
 LANGUAGE sql
 STABLE
AS $function$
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
    ('sessionPractitionersTitle','{}'::text[]),('sessionTimetablePractitioner','{}'::text[]),
    -- #3635: who comes to a session, on its roster
    ('sessionRosterParticipants','{}'::text[])
  ) as t(key, placeholders);
$function$
