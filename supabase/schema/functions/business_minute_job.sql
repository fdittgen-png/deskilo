-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minute_job(p_job text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return case p_job
    when 'deskilo-sessions-ahead' then public.session_generate_ahead()
    when 'deskilo-stock-cycle-counts' then public.stock_cycle_counts_due()
    when 'deskilo-session-room-hire' then public.session_room_hire_bill_tick()
    when 'deskilo-session-attendance' then public.session_attendance_close_tick()
    when 'deskilo-session-deposit-holds' then (public.session_deposit_holds_tick() ->> 'holds_lapsed')::integer
    when 'deskilo-class-purchase-holds' then (public.session_place_purchase_holds_tick() ->> 'holds_lapsed')::integer
    when 'deskilo-session-offers' then (select sum(e.value::integer) from jsonb_each_text(public.session_offers_tick()) e)
    when 'deskilo-session-join-requests' then public.session_join_requests_lapse_tick()
    when 'deskilo-session-notices' then (select sum(e.value::integer) from jsonb_each_text(public.session_notices_dispatch()) e)
  end;
end
$function$
