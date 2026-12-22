-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_class_prices_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(session_id uuid, price_minor bigint, currency text, vat_charged boolean, vat_percent numeric, covered boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with caller as (
    select public.session_caller_member(p_workspace_id) as member_id,
           public.workspace_charges_vat(p_workspace_id) as charges_vat,
           public.workspace_default_vat_rate_id(p_workspace_id) as default_rate,
           public.feature_effective(p_workspace_id, 'sessionPasses') as passes)
  select s.id, s.offered_price_minor, s.currency, c.charges_vat,
         case when c.charges_vat then
           public.vat_rate_percent_at(coalesce(sv.vat_rate_id, c.default_rate),
                                      (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) end,
         -- a place the caller has says what paid it; without one, what they hold is asked
         coalesce((select b.paid_kind is not distinct from 'session_entitlement' from public.session_bookings b
                    where b.session_id = s.id and b.member_id = c.member_id and b.state in ('booked', 'attended', 'no_show')
                    limit 1 -- a person has one live booking in a class
                  ), c.passes and public.session_entitlement_covers(p_workspace_id, c.member_id, s.id))
    from caller c
    join public.sessions s on s.workspace_id = p_workspace_id
    join public.workspaces w on w.id = s.workspace_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where c.member_id is not null
     and public.feature_effective(p_workspace_id, 'sessions') and not public.mcp_is_delegated()
     and s.state = 'scheduled' and s.origin <> 'appointment' and s.offered_price_minor > 0
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= make_interval(days => 366);
$function$
