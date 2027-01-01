-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.check_in_my_class_v1(p_request_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_workspace constant uuid := public.me_class_booked_at(auth.uid(), p_booking_id);
begin
  if v_workspace is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_check_in_me_v1(v_workspace, p_request_id, p_booking_id);
end;
$function$
