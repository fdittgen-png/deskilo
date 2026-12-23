-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_course_once(p_workspace_id uuid, p_request_id uuid, p_series_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_enrolment uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_series_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), 'course', p_series_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_enrolment := (public.session_course_enrol_core(p_workspace_id, p_series_id, p_member_id, null)).id;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_enrolment,
    'sessions', (select count(*) from public.session_bookings b
                  where b.workspace_id = p_workspace_id and b.enrolment_id = v_enrolment), 'replayed', false));
end;
$function$
