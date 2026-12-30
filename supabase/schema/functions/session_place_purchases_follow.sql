-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchases_follow(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pp public.session_place_purchases;
  v_m public.invoice_matches;
  v_total bigint;
  v_b public.session_bookings;
begin
  select * into v_pp from public.session_place_purchases d where d.invoice_id = p_invoice_id for update;
  if v_pp.id is null then
    return;
  end if;
  select * into v_m from public.invoice_matches m where m.invoice_id = p_invoice_id;
  select i.total_cents into v_total from public.invoices i where i.id = p_invoice_id;
  if v_pp.state = 'held' and v_pp.hold_until > public.business_now(v_pp.workspace_id) and v_m.status = 'confirmed'
     and (v_m.paid_cents >= v_total or v_m.writeoff_at is not null
          or public.invoice_settled_by_payment(p_invoice_id)) then
    select * into v_b from public.session_bookings b where b.id = v_pp.booking_id and b.state = 'held' for update;
    if v_b.id is not null then
      begin
        update public.session_bookings set state = 'booked', held_until = null where id = v_b.id;
        -- paid first: the pass counts only once its purchase is paid, so it is activated now and then used here
        update public.session_place_purchases set state = 'paid', settled_at = public.business_now(v_pp.workspace_id) where id = v_pp.id;
        perform public.session_entitlements_follow_settlement(v_pp.workspace_id, p_invoice_id);
        perform public.session_entitlement_take(v_pp.workspace_id, v_b.id);
      exception when sqlstate 'DKO03' then
        -- nothing pays for it after all (the pass was revoked or the passes turned off meanwhile): the place stays held,
        -- its hold lapses as unpaid and the money becomes late money -- never a place nobody paid for
        null;
      end;
    end if;
  elsif v_pp.state = 'lapsed' then
    perform public.session_place_purchase_late(v_pp.id, 'match', p_invoice_id,
      case when v_m.status = 'confirmed' then coalesce(v_m.paid_cents, 0) else 0 end, null);
  end if;
end;
$function$
