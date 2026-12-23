-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_payment(p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when e.id is not null then public.session_enrolment_payment(e.id) else
         jsonb_build_object('open_minor', o.minor, 'currency', s.currency,
                            'paid_by', public.session_place_paid_by(b.id),
                            'pass_held', o.minor is not null and public.feature_effective(b.workspace_id, 'sessionPasses')
                                         and public.session_entitlement_covers(b.workspace_id, b.member_id, b.session_id)) end
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    left join public.session_enrolments e on e.id = b.enrolment_id and e.price_minor is not null,
         lateral (select public.session_place_open_minor(b.id) as minor) o
   where b.id = p_booking_id;
$function$
