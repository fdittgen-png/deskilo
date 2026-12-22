-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_cancelled(p_r session_room_reservations, p_me uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_h public.session_room_hires;
  v_owed bigint;
begin
  select h.* into v_h from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
   where h.reservation_id = p_r.id and h.superseded_at is null and p.member_id = p_me;
  -- a request costs nothing to withdraw, unless it stood before and its practitioner moved it after the deadline
  if v_h.id is null or (p_r.state <> 'reserved' and p_r.hire_deadline_kept is null) or now() <= v_h.cancel_until or not public.session_room_hire_on(p_r.workspace_id)
     or public.session_room_hire_employed(p_r.workspace_id, v_h.practitioner_id, v_h.starts_at) then
    return false;
  end if;
  v_owed := round(v_h.amount_minor * v_h.late_share_percent / 100.0);
  if v_owed = 0 then
    return false;
  end if;
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  values (p_r.workspace_id, p_r.id, 'late_cancellation', v_h.customer_member_id, v_h.service_id,
          public.workspace_today(p_r.workspace_id),
          public.session_room_hire_label(v_h, v_h.service_id) || ' · ' || v_h.late_share_percent || ' %',
          'flat', 1, v_owed, v_owed, v_h.currency)
  on conflict (reservation_id) do nothing;
  return true;
end;
$function$
