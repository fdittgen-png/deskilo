-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_booking_invoice_v1(p_reservation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not exists (select 1 from public.me_own_members(auth.uid()) own join public.reservations r on r.member_id = own.id where r.id = p_reservation_id) then
    perform public.refuse('DKN04', '{"reason": "booking"}'::jsonb, 'no such booking of yours');
  end if;
  return jsonb_build_object('invoice', public.me_booking_invoice(p_reservation_id));
end;
$function$
