-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_cancel_v1(p_meeting uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_meeting_caller();
begin
  update public.me_meetings m set cancelled_at = now()
   where m.id = p_meeting and m.organiser = v_me and m.cancelled_at is null;
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'cancelled', true);
end;
$function$
