-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_quote_v1(p_workspace_id uuid, p_room_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_practitioner_id uuid DEFAULT NULL::uuid, p_reservation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_moved public.session_room_reservations;
  v_who public.session_practitioners;
  v_hire jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_reservation_id is not null then
    v_moved := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
    if v_moved.purpose <> 'own_work' then
      return '{"charged": false}'::jsonb;
    end if;
  end if;
  -- a reservation keeps its practitioner, also one retired since
  select * into v_who from public.session_practitioners p
   where p.workspace_id = p_workspace_id
     and case when v_moved.id is not null then p.id = v_moved.practitioner_id
              when p_practitioner_id is null then p.member_id = v_me and p.retired_at is null
              else p.id = p_practitioner_id and p.retired_at is null end;
  if not v_any and v_who.member_id is distinct from v_me then
    perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
  elsif v_who.id is null then
    perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
  elsif not exists (select 1 from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id
                      and (r.retired_at is null or r.id = v_moved.room_id)) then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  -- a time no reservation can have is refused as one, not for want of a price
  perform public.session_room_reservation_span('own_work', p_starts_at, p_ends_at, 0, 0);
  if v_moved.id is not null and (p_room_id, p_starts_at, p_ends_at) = (v_moved.room_id, v_moved.starts_at, v_moved.ends_at) then
    -- not a move: the price in force stays
    select to_jsonb(h) into v_hire from public.session_room_hires h where h.reservation_id = v_moved.id and h.superseded_at is null;
  else
    v_hire := public.session_room_hire_terms_for(p_workspace_id, p_room_id, 'own_work', v_who.id, p_starts_at, p_ends_at, v_me, v_moved.id);
  end if;
  if v_hire is null then
    return '{"charged": false}'::jsonb;
  elsif not public.session_room_hire_reads(p_workspace_id, v_who.id, coalesce(coalesce(v_moved.happened_at, v_moved.created_datetime), public.business_now(p_workspace_id))) then
    return '{"charged": true, "hidden": true}'::jsonb;
  end if;
  return jsonb_build_object('charged', true, 'unit', v_hire -> 'unit', 'mode', v_hire -> 'mode', 'units', v_hire -> 'units',
    'unit_price_minor', v_hire -> 'unit_price_minor', 'amount_minor', v_hire -> 'amount_minor', 'currency', v_hire -> 'currency',
    'cancel_until', v_hire -> 'cancel_until', 'late_share_percent', v_hire -> 'late_share_percent');
end;
$function$
