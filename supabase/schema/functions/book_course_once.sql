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
  v_session uuid;
  v_b public.session_bookings;
  v_count int := 0;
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
  insert into public.session_enrolments (workspace_id, course_series_id, member_id)
  values (p_workspace_id, p_series_id, p_member_id) returning id into v_enrolment;
  -- the occurrences in a fixed order: two enrolments into one course lock them the same way
  for v_session in select s.id from public.sessions s
                    where s.workspace_id = p_workspace_id and s.course_series_id = p_series_id and s.state = 'scheduled'
                    order by s.starts_at, s.id
  loop
    v_b := public.session_book_core(p_workspace_id, v_session, p_member_id, false);
    update public.session_bookings set enrolment_id = v_enrolment where id = v_b.id;
    v_count := v_count + 1;
  end loop;
  if v_count = 0 then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this course has no session to book');
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_enrolment,
    'sessions', v_count, 'replayed', false));
end;
$function$
