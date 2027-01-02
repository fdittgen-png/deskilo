-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_table()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select $json${"steps":{"invoice":["legal_identity","payment_methods"],"class_booking":["session_services","session_timetable","member_rights"],"appointment":["session_services","session_practitioners","member_rights"],"place_booking":["places","pricing","member_rights"],"membership_fee":["pricing","invite"],"quote":["legal_identity"],"time":[]},"needs":{"invoice":"invoicing","class_booking":"sessions","appointment":"sessionAppointments","place_booking":"placeBooking","membership_fee":"subscriptionInvoices","quote":"customerQuotes","time":"projectTime"},"order":{"coworking":["place_booking","membership_fee","invoice"],"studio":["class_booking","appointment","invoice"],"practice":["appointment","class_booking","invoice"],"salon":["appointment","class_booking","invoice"],"freelancer":["invoice","quote","time"],"shop":["invoice"],"service":["invoice","quote","time"],"association":["membership_fee","invoice","place_booking"]},"usual_order":["place_booking","class_booking","appointment","invoice","membership_fee"],"all":["invoice","class_booking","appointment","place_booking","membership_fee","quote","time"]}$json$::jsonb;
$function$
