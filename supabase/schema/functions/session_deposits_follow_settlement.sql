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
  v_a record;
begin
  select * into v_d from public.session_deposits d where d.invoice_id = p_invoice_id for update;
  if v_d.id is null then
    return;
  end if;
  select * into v_a from public.invoice_paid_answer(p_invoice_id);
  if v_d.state = 'held' and v_a.whole then
    perform 1 from public.sessions s where s.id = v_d.session_id and s.state = 'held_for_payment' for update;
    if found and exists (select 1 from public.session_bookings b where b.id = v_d.booking_id and b.state = 'held') then
      update public.sessions set state = 'scheduled', hold_until = null where id = v_d.session_id;
      update public.session_bookings set state = 'booked', held_until = null where id = v_d.booking_id;
      update public.session_deposits set state = 'paid', settled_at = now() where id = v_d.id; -- real time: the moment it was settled
    end if;
  elsif v_d.state = 'lapsed' and not (v_a.collected and public.session_late_known(v_d.late_sources, p_invoice_id) = v_a.cents) then
    perform public.session_deposit_late(v_d.id, 'match', p_invoice_id, v_a.cents, null);
  end if;
end;
$function$
