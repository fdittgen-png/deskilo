-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_worth_open(p_session_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(distinct r.reason order by r.reason), '{}')
    from public.sessions s join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
    left join public.session_deposits d on d.booking_id = b.id
    cross join lateral (
      select 'to_pay' as reason
       where b.state = 'held' or d.state = 'held' or public.session_place_open_minor(b.id) is not null
          or (s.origin = 'appointment' and s.offered_price_minor > 0 and d.id is null and (b.state = 'booked' or (b.state = 'attended'
               and public.business_day(s.workspace_id, s.starts_at) < public.appointment_charged_from())) and b.paid_kind is null)
          or exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and public.session_enrolment_open_minor(e.id) is not null)
      union all
      select 'not_invoiced' where d.state = 'paid' and d.outcome is null and s.offered_price_minor > d.amount_minor
      union all
      select 'membership' from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
       where u.booking_id = b.id and u.state = 'used' and e.product ->> 'sessions' is null
      union all
      select 'unreadable' from public.session_sale_allocations a where a.workspace_id = b.workspace_id and a.booking_id = b.id and a.basis = 'open') r
   where s.id = p_session_id
$function$
