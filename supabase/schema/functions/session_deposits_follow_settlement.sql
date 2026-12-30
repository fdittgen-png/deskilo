-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposits_follow_settlement(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_m public.invoice_matches;
  v_total bigint;
begin
  select * into v_d from public.session_deposits d where d.invoice_id = p_invoice_id for update;
  if v_d.id is null then
    return;
  end if;
  select * into v_m from public.invoice_matches m where m.invoice_id = p_invoice_id;
  select i.total_cents into v_total from public.invoices i where i.id = p_invoice_id;
  if v_d.state = 'held' and v_m.status = 'confirmed'
     and (v_m.paid_cents >= v_total or public.invoice_settled_by_payment(p_invoice_id)) then
    perform 1 from public.sessions s where s.id = v_d.session_id and s.state = 'held_for_payment' for update;
    if found and exists (select 1 from public.session_bookings b where b.id = v_d.booking_id and b.state = 'held') then
      update public.sessions set state = 'scheduled', hold_until = null where id = v_d.session_id;
      update public.session_bookings set state = 'booked', held_until = null where id = v_d.booking_id;
      update public.session_deposits set state = 'paid', settled_at = public.business_now(v_d.workspace_id) where id = v_d.id;
    end if;
  elsif v_d.state = 'lapsed' then
    perform public.session_deposit_late(v_d.id, 'match', p_invoice_id,
      case when v_m.status = 'confirmed' then coalesce(v_m.paid_cents, 0) else 0 end, null);
  end if;
end;
$function$
