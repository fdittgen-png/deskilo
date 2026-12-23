-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_payment(p_enrolment_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('course', c.title, 'open_minor', public.session_enrolment_open_minor(e.id), 'currency', e.currency,
                            'paid_by', public.session_enrolment_paid_by(e.id), 'pass_held', false)
    from public.session_enrolments e join public.session_course_series c on c.id = e.course_series_id
   where e.id = p_enrolment_id;
$function$
