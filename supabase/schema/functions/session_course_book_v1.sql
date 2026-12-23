-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_book_v1(p_workspace_id uuid, p_request_id uuid, p_course_series_id uuid, p_member_id uuid, p_agreed_minor bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_e public.session_enrolments;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_course_series_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), 'course_book', p_course_series_id, p_member_id, coalesce(p_agreed_minor::text, 'any'))));
  if v_done is not null then
    return v_done;
  end if;
  v_e := public.session_course_enrol_core(p_workspace_id, p_course_series_id, p_member_id, p_agreed_minor);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_e.id,
    'sessions', (select count(*) from public.session_bookings b where b.enrolment_id = v_e.id),
    'price_minor', v_e.price_minor, 'currency', v_e.currency, 'open_minor', public.session_enrolment_open_minor(v_e.id),
    'first_starts_at', v_e.first_starts_at, 'cancel_deadline', v_e.cancel_deadline, 'replayed', false));
end;
$function$
