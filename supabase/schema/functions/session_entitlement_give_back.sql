-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_give_back(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_use public.session_entitlement_uses;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used' for update;
  if v_use.id is null then
    -- nothing was taken from a pass: an invoice of the place alone is credited instead
    return public.session_place_invoice_back(p_workspace_id, p_booking_id);
  end if;
  update public.session_entitlement_uses set state = 'given_back', given_back_at = public.business_now(p_workspace_id) where id = v_use.id;
  -- what paid for the session comes back to it; its validity stays as it is
  update public.session_entitlements set sessions_left = sessions_left + v_use.units
   where id = v_use.entitlement_id and sessions_left is not null;
  update public.session_bookings set paid_kind = null, paid_ref = null where id = p_booking_id and paid_ref = v_use.id;
  return jsonb_build_object('given_back', true, 'use_id', v_use.id, 'entitlement_id', v_use.entitlement_id);
end;
$function$
