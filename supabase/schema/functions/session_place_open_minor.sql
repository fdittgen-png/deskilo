-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_open_minor(p_booking_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.offered_price_minor
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.id = p_booking_id and s.offered_price_minor > 0 and s.origin <> 'appointment'
     and b.state in ('booked', 'attended', 'no_show')
     and public.session_place_paid_by(b.id) is null
     and not exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and e.price_minor is not null)
     -- the rules the place was booked under say what a no-show costs
     and not (b.state = 'no_show' and exists (
           select 1 from public.session_rule_versions r
            where r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
              and r.rules ->> 'no_show_cost' = 'nothing'))
     -- an accepted late check-in gave the session back: the business decided that it costs nothing
     and not exists (select 1 from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'given_back');
$function$
