-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_open_places_v1(p_workspace_id uuid)
 RETURNS TABLE(currency text, places integer, open_minor bigint, oldest_session_id uuid, oldest_starts_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'reading the open places is not allowed');
  end if;
  return query
    -- the places that may be open, without those a pass paid: they are most of a studio's past, and are not asked one by one
    with candidate as materialized (
      select b.id, s.id as session_id, s.starts_at, s.currency
        from public.session_bookings b
        join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
       where b.workspace_id = p_workspace_id and b.state in ('booked', 'attended', 'no_show')
         and s.offered_price_minor > 0 and s.state in ('scheduled', 'completed') -- the sessions that have a roster
         and not (b.paid_kind is not distinct from 'session_entitlement'
                  and exists (select 1 from public.session_entitlement_uses u where u.id = b.paid_ref)))
    select k.currency, count(*)::int, sum(o.minor)::bigint,
           (array_agg(k.session_id order by k.starts_at, k.session_id))[1], min(k.starts_at)
      from candidate k, lateral (select public.session_place_open_minor(k.id) as minor) o
     where o.minor is not null
     group by k.currency
     order by k.currency;
end;
$function$
