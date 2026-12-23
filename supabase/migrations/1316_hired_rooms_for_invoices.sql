-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function restated: whoever only issues invoices is answered instead of refused, with fewer fields; everybody else
--  reads what they read before)
--
-- Whoever issues invoices finds the hired rooms on the plan of the rooms.
--   * session_room_reservations_v1 answers to issueInvoices too. A reservation whose hire is or will be on an invoice is
--     read with its room, its time, its practitioner and the state of the hire: what the invoice's line names anyway.
--     Not the note, not the purpose, not who made or moved it.
--   * Every other reservation stays a taken room for them: no name, no reservation.
--   * A hire will be on an invoice when the reservation holds its room and its practitioner is no employee on that day; one
--     not approved yet is not counted. With the feature switched off nothing is named, as nothing can be invoiced.
-- Refusals: DKN01 without any of the rights, as before.

-- restates 1286
CREATE OR REPLACE FUNCTION public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  -- invoices the hire of a room, and so reads what such an invoice names
  v_bills boolean := public.has_permission(p_workspace_id, 'issueInvoices') and public.feature_effective(p_workspace_id, 'sessionRoomHire');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions')
     or not (v_any or v_bills or public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'reserveRooms')
             or exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.member_id = v_me)) then
    perform public.refuse('DKN01', null, 'not allowed to read the room reservations');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a window of at most 62 days');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('room_id', x.room_id, 'room', r.name, 'held_from', lower(x.occupied),
                                        'held_until', upper(x.occupied), 'mine', o.mine)
             || case when v_any or o.mine then jsonb_build_object('reservation_id', x.id, 'state', x.state,
                  'purpose', x.purpose, 'practitioner_id', x.practitioner_id, 'practitioner', p.display_name,
                  'starts_at', x.starts_at, 'ends_at', x.ends_at, 'buffer_before_minutes', x.buffer_before_minutes,
                  'buffer_after_minutes', x.buffer_after_minutes, 'note', x.note,
                  'made_by', public.session_room_actor(x.practitioner_id, x.reserved_by),
                  'moved_by', public.session_room_actor(x.practitioner_id, x.moved_by))
                when i.hire is not null then jsonb_build_object('reservation_id', x.id, 'practitioner_id', x.practitioner_id,
                  'practitioner', p.display_name, 'starts_at', x.starts_at, 'ends_at', x.ends_at, 'hire', i.hire)
                else '{}'::jsonb end
             order by lower(x.occupied), r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
      -- null for a reservation that is on no invoice and will be on none
      left join lateral (
        select case when c.invoice_id is not null then 'invoiced'
                    when c.id is not null or x.ends_at <= now() then 'due'
                    else 'to_come' end as hire
          from public.session_room_hires h
          left join public.session_room_hire_charges c on c.workspace_id = h.workspace_id and c.reservation_id = h.reservation_id
         where v_bills and h.workspace_id = x.workspace_id and h.reservation_id = x.id and h.superseded_at is null
           and (c.id is not null
                or (x.state = 'reserved' and not public.session_room_hire_employed(x.workspace_id, h.practitioner_id, h.starts_at)))) i on true
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and x.occupied && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_room_reservations_v1(uuid, timestamptz, timestamptz) to authenticated;

select public.set_deskilo_schema_version(1316);
