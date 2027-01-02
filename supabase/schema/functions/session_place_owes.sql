-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_owes(p_booking_id uuid, p_state text, p_late boolean, p_deposit_back boolean)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.offered_price_minor
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.id = p_booking_id and s.offered_price_minor > 0
     and case when s.origin = 'appointment' then
           public.business_day(s.workspace_id, s.starts_at) >= public.appointment_charged_from()
           -- only booked, it owes nothing yet; cancelled, only the person's late cancellation may cost
           and (p_state in ('attended', 'no_show')
                or (p_state = 'cancelled' and p_late and public.session_booking_rule_costs(b.id, 'late_cost')))
           -- a deposit collects on its own way, until it is given back
           and not exists (select 1 from public.session_deposits d
                            where d.booking_id = b.id
                              and (d.state = 'held'
                                   or (d.state = 'paid' and case when d.outcome is null then not p_deposit_back
                                                                 else d.outcome <> 'returned' end)))
         else p_state in ('booked', 'attended', 'no_show') end
     and public.session_place_paid_by(b.id) is null
     and not exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and e.price_minor is not null)
     -- the rules the place was booked under say what a no-show costs
     and (p_state <> 'no_show' or public.session_booking_rule_costs(b.id, 'no_show_cost'))
     -- an accepted late check-in gave the session back: the business decided that it costs nothing
     and not exists (select 1 from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'given_back');
$function$
