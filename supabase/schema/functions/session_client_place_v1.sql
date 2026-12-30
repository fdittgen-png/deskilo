-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_client_place_v1(p_workspace_id uuid, p_session_id uuid, p_member_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_any boolean := public.session_books_for_anyone(p_workspace_id);
  v_opens timestamptz;
  v_out jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (v_any or (public.has_permission(p_workspace_id, 'checkInSessions')
                       and (p_member_id is null or public.session_client_is_mine(p_workspace_id, p_member_id)))) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  select * into v_s from public.sessions s
   where s.workspace_id = p_workspace_id and s.id = p_session_id and s.origin <> 'appointment';
  if v_s.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_opens := public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, 'roster');
  v_out := jsonb_build_object(
    'starts_at', v_s.starts_at, 'check_in_opens_at', v_opens, 'check_in_open', public.business_now(p_workspace_id) >= v_opens,
    'full', public.session_places_taken(v_s.id) >= v_s.capacity,
    'waiting_list', (public.session_booking_rules(p_workspace_id, v_s.service_id) ->> 'waiting_list')::boolean,
    'booked_state', (select b.state from public.session_bookings b
                      where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id
                        and b.state in ('booked', 'held', 'attended', 'no_show', 'waiting') limit 1));
  if not v_any or coalesce(v_s.offered_price_minor, 0) = 0 then
    return v_out;
  end if;
  return v_out || jsonb_build_object(
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'stays_open', public.session_may_leave_open(p_workspace_id, p_member_id),
    'vat_percent', case when public.workspace_charges_vat(p_workspace_id) then (
      select public.vat_rate_percent_at(coalesce(sv.vat_rate_id, public.workspace_default_vat_rate_id(p_workspace_id)),
               (v_s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
        from public.services sv join public.workspaces w on w.id = sv.workspace_id
       where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id) end,
    'pays_with', case when public.feature_effective(p_workspace_id, 'sessionPasses') then (
      select jsonb_build_object('entitlement_id', e.id, 'name', e.product ->> 'name', 'unit', e.unit,
                                'sessions_left', e.sessions_left)
        from public.session_entitlement_payers(p_workspace_id, p_member_id, v_s.id) p
        join public.session_entitlements e on e.id = p.entitlement_id
       order by p.position limit 1) end);
end;
$function$
