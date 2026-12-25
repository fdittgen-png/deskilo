-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_save_v1(p_meeting uuid, p_title text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_place text, p_link text, p_note text, p_guests uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := public.me_meeting_caller();
begin
  -- before the revision is read: another save of this person that is still running would leave it behind
  perform pg_advisory_xact_lock(hashtextextended('me_meeting:' || v_me::text, 0));
  return jsonb_build_object('id', public.me_meeting_save_core(v_me, gen_random_uuid(), p_meeting,
    (select m.revision from public.me_meetings m where m.id = p_meeting and m.organiser = v_me),
    p_title, p_starts_at, p_ends_at, p_place, p_link, p_note, p_guests) -> 'id');
end;
$function$
