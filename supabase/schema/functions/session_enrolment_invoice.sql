-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_invoice(p_workspace_id uuid, p_request_id uuid, p_enrolment_id uuid)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_service_invoice(p_workspace_id, p_request_id, public.member_record_kept(e.member_id), c.service_id, c.title, e.price_minor, e.currency,
                                        e.first_starts_at)
    from public.session_enrolments e join public.session_course_series c on c.id = e.course_series_id
   where e.workspace_id = p_workspace_id and e.id = p_enrolment_id;
$function$
