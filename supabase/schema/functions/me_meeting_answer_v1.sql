-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_meeting_answer_v1(p_meeting uuid, p_answer text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.me_meeting_caller();
begin
  if p_answer is null or p_answer not in ('accepted', 'declined') then
    raise exception 'a guest accepts or declines' using errcode = 'DKN02', detail = 'meeting_answer';
  end if;
  update public.me_meeting_guests g set answer = p_answer, answered_at = now()
   where g.meeting_id = p_meeting and g.user_id = v_me
     and exists (select 1 from public.me_meetings m where m.id = g.meeting_id
                   and (m.cancelled_at is null or p_answer = 'declined')
                   and not public.account_blocked_between(m.organiser, v_me));
  if not found then
    raise exception 'no such meeting' using errcode = 'DKN04', detail = 'meeting_not_found';
  end if;
  return jsonb_build_object('id', p_meeting, 'answer', p_answer);
end;
$function$
