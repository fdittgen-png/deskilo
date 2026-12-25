-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_cancel_core(p_me uuid, p_meeting uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- called off already, by this person: said again, not refused
  update public.me_meetings m
     set cancelled_at = coalesce(m.cancelled_at, now()), revision = m.revision + (m.cancelled_at is null)::integer
   where m.id = p_meeting and m.organiser = p_me;
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'cancelled', true);
end;
$function$
