-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_keeps_invoice(p_booking_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_bookings b join public.session_enrolments e on e.id = b.enrolment_id
                  where b.id = p_booking_id and b.paid_kind = 'invoice' and e.price_minor is not null
                    and (e.state = 'active' or e.price_kept));
$function$
