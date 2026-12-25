-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_save_v2(p_request uuid, p_meeting uuid, p_revision integer, p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_place text, p_link text, p_note text, p_guests uuid[])
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.me_meeting_save_core(public.me_meeting_caller(), p_request, p_meeting, p_revision, p_title, p_starts_at, p_ends_at,
                                     p_place, p_link, p_note, p_guests)
$function$
