-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_missing_steps()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{
    "no_class": "session_timetable",
    "class_full": "session_timetable",
    "no_teacher": "session_practitioners",
    "no_room": "session_rooms",
    "no_service": "session_services",
    "nobody_offers": "session_practitioners",
    "no_hours": "session_practitioners",
    "nothing_free": "session_practitioners",
    "no_place": "places",
    "no_open_day": "hours",
    "no_price": "pricing",
    "no_fee": "pricing",
    "nobody_on_fee": "invite",
    "members_may_not_book": "member_rights",
    "no_identity": "legal_identity",
    "no_vat": "legal_identity",
    "no_customer": null,
    "no_project": null,
    "no_open_project": null
  }'::jsonb
$function$
