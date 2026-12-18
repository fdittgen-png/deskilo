-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_member_id is null or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  return public.appointment_book_core(p_workspace_id, p_request_id, p_service_id, p_practitioner_id, p_starts_at,
                                      p_member_id);
end;
$function$
