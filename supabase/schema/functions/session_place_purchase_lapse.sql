-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchase_lapse(p_purchase uuid, p_released boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pp public.session_place_purchases;
  v_inv public.invoices;
  v_actor public.members;
  v_note uuid;
begin
  select * into v_pp from public.session_place_purchases d where d.id = p_purchase;
  if v_pp.id is null then
    return false;
  end if;
  perform 1 from public.payment_intents p
   where p.workspace_id = v_pp.workspace_id and v_pp.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
   order by p.id for update;
  perform 1 from public.invoices i
   where i.id in (v_pp.invoice_id, (select s.collector_id from public.invoice_standing(v_pp.invoice_id) s)) order by i.id for update;
  select * into v_inv from public.invoices i where i.id = v_pp.invoice_id for update;
  select * into v_pp from public.session_place_purchases d where d.id = p_purchase for update;
  if v_pp.state <> 'held' or (not p_released and v_pp.hold_until > public.business_now(v_pp.workspace_id)) then
    return false;
  end if;
  perform public.session_place_purchases_follow(v_pp.invoice_id);
  if (select d.state from public.session_place_purchases d where d.id = p_purchase) <> 'held' then
    return false;
  end if;
  update public.payment_intents p set claim_withdrawn_at = public.business_now(v_pp.workspace_id)
   where p.workspace_id = v_pp.workspace_id and v_pp.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  -- the place before the credit note: the cancellation core takes the person's lock and then the session's, the order a
  -- purchase takes them in before it issues its invoice
  if exists (select 1 from public.session_bookings b where b.id = v_pp.booking_id and b.state = 'held') then
    perform public.session_cancel_core(v_pp.workspace_id, md5('class_purchase_lapse:' || v_pp.id::text)::uuid,
                                       v_pp.booking_id);
  end if;
  -- the whole invoice is credited only while nothing used its pass: a used part stays invoiced, and money for it is
  -- the late money the business settles. Unpaid, the pass is never active, so this holds for every lapse today.
  if not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = v_pp.entitlement_id
                    and u.state = 'used') then
    select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
    v_note := public.invoice_credit_note_whole_core(v_pp.workspace_id, v_pp.invoice_id, v_actor,
                                                    md5('class_purchase_credit:' || v_pp.id::text)::uuid);
  end if;
  update public.session_place_purchases
     set state = 'lapsed', lapsed_at = public.business_now(v_pp.workspace_id), lapse_reason = case when p_released then 'released' else 'expired' end,
         credit_note_id = v_note
   where id = v_pp.id;
  -- the pass goes with the lapsed purchase whatever it was used for: it never pays for another class
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.id = v_pp.entitlement_id and e.state <> 'revoked';
  -- money the invoice already holds (settled after the hold ended) is late money
  perform public.session_place_purchases_follow(v_pp.invoice_id);
  return true;
end;
$function$
