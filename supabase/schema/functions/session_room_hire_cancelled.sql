-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_cancelled(p_r session_room_reservations, p_me uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_owed bigint := public.session_room_hire_late_due(p_r, p_me);
begin
  if v_owed = 0 then
    return false;
  end if;
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  select p_r.workspace_id, p_r.id, 'late_cancellation', h.customer_member_id, h.service_id,
         public.workspace_today(p_r.workspace_id),
         public.session_room_hire_label(h, h.service_id) || ' · ' || h.late_share_percent || ' %',
         'flat', 1, v_owed, v_owed, h.currency
    from public.session_room_hires h where h.reservation_id = p_r.id and h.superseded_at is null
  on conflict (reservation_id) do nothing;
  return true;
end;
$function$
