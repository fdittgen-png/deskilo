-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_v1(p_workspace_id uuid, p_reservation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_r public.session_room_reservations;
begin
  if v_me is null then
    perform public.refuse('DKN01', null, 'not allowed to read the price of a reservation');
  end if;
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  if v_r.id is null
     or not public.session_room_hire_reads(p_workspace_id, v_r.practitioner_id, coalesce(v_r.happened_at, v_r.created_datetime)) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  return jsonb_build_object(
    'prices', coalesce((select jsonb_agg(jsonb_build_object('room_id', h.room_id, 'starts_at', h.starts_at, 'ends_at', h.ends_at,
        'unit', h.unit, 'mode', h.mode, 'units', h.units, 'unit_price_minor', h.unit_price_minor, 'amount_minor', h.amount_minor,
        'currency', h.currency, 'cancel_until', h.cancel_until, 'late_share_percent', h.late_share_percent,
        'superseded_at', h.superseded_at) order by h.superseded_at desc nulls first, h.id)
        from public.session_room_hires h where h.workspace_id = p_workspace_id and h.reservation_id = v_r.id), '[]'::jsonb),
    'charge', (select jsonb_build_object('kind', c.kind, 'amount_minor', c.amount_minor, 'currency', c.currency,
        'service_date', c.service_date, 'invoice_id', c.invoice_id, 'invoice_number', i.number, 'held_reason', c.held_reason)
        from public.session_room_hire_charges c left join public.invoices i on i.id = c.invoice_id
       where c.workspace_id = p_workspace_id and c.reservation_id = v_r.id),
    'cancel_now_minor', case when v_r.state <> 'cancelled' and v_r.ends_at > public.business_now(p_workspace_id)
                             then public.session_room_hire_late_due(v_r, v_me) end);
end;
$function$
