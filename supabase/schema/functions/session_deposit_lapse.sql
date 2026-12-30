-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_lapse(p_deposit uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.session_deposits;
  v_inv public.invoices;
  v_actor public.members;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit;
  perform 1 from public.payment_intents p
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
   order by p.id for update;
  perform 1 from public.invoices i
   where i.id in (v_d.invoice_id, (select s.collector_id from public.invoice_standing(v_d.invoice_id) s)) order by i.id for update;
  select * into v_inv from public.invoices i where i.id = v_d.invoice_id for update;
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'held' or v_d.hold_until > public.business_now(v_d.workspace_id) then
    return false;
  end if;
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
  if (select d.state from public.session_deposits d where d.id = p_deposit) <> 'held' then
    return false;
  end if;
  update public.payment_intents p set claim_withdrawn_at = public.business_now(v_d.workspace_id)
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
  update public.session_deposits
     set state = 'lapsed', lapsed_at = public.business_now(v_d.workspace_id),
         credit_note_id = public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                            md5('session_deposit_lapse:' || v_d.id::text)::uuid)
   where id = v_d.id;
  perform 1 from public.sessions s where s.id = v_d.session_id for update;
  update public.sessions set state = 'expired', state_reason = 'hold_lapsed', hold_until = null
   where id = v_d.session_id and state = 'held_for_payment';
  update public.session_bookings
     set state = 'cancelled', held_until = null, cancelled_at = public.business_now(v_d.workspace_id), cancelled_late = false
   where id = v_d.booking_id and state <> 'cancelled';
  -- money the invoice already holds (settled after the hold ended, or for a booking no longer held) is late money
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
  return true;
end;
$function$
