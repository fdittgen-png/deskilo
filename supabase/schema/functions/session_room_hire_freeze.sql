-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_freeze(p_workspace_id uuid, p_reservation_id uuid, p_terms jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.session_room_hires h set superseded_at = public.business_now(p_workspace_id)
   where h.workspace_id = p_workspace_id and h.reservation_id = p_reservation_id and h.superseded_at is null;
  if p_terms is null then
    return;
  end if;
  insert into public.session_room_hires (workspace_id, reservation_id, practitioner_id, holder_member_id, customer_member_id,
    room_id, starts_at, ends_at, price_line_id, owner_kind, unit, mode, units, unit_price_minor, amount_minor, currency,
    service_id, cancel_until, late_share_percent)
  select p_workspace_id, p_reservation_id, t.practitioner_id, t.holder_member_id, t.customer_member_id, t.room_id,
         t.starts_at, t.ends_at, t.line_id, t.owner_kind, t.unit, t.mode, t.units, t.unit_price_minor, t.amount_minor,
         t.currency, t.service_id, t.cancel_until, t.late_share_percent
    from jsonb_to_record(p_terms) as t(practitioner_id uuid, holder_member_id uuid, customer_member_id uuid, room_id uuid,
      starts_at timestamptz, ends_at timestamptz, line_id uuid, owner_kind text, unit text, mode text, units int,
      unit_price_minor bigint, amount_minor bigint, currency text, service_id uuid, cancel_until timestamptz,
      late_share_percent int);
end;
$function$
