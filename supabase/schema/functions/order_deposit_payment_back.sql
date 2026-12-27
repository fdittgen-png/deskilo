-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_payment_back(p_ledger_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_d public.customer_quote_deposits;
  v_actor public.members;
begin
  select * into v_d from public.customer_quote_deposits d where d.payment_ledger_id = p_ledger_id;
  if v_d.id is null then return; end if;
  perform 1 from public.invoices i where i.id = v_d.invoice_id for update;
  delete from public.invoice_match_payments p where p.invoice_id = v_d.invoice_id and p.payment_ledger_id = p_ledger_id;
  delete from public.invoice_matches m where m.invoice_id = v_d.invoice_id and m.payment_ledger_id = p_ledger_id
     and not exists (select 1 from public.invoice_match_payments p where p.invoice_id = m.invoice_id);
  if public.deposit_deducted_by(v_d.invoice_id) is not null
     -- a payment taken back is a fact: a deposit credited in part cannot be credited whole, and that never refuses it
     or exists (select 1 from public.invoices c where c.workspace_id = v_d.workspace_id and c.credit_of_invoice_id = v_d.invoice_id and c.voided_at is null)
     or not exists (select 1 from public.order_deposits_standing(v_d.order_id, null) s where s.id = v_d.id) then return; end if;
  select * into v_actor from public.members m where m.workspace_id = v_d.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_actor.id is null then select * into v_actor from public.members m where m.id = v_d.asked_by_member_id; end if;
  perform public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor, md5('order_deposit_back:' || p_ledger_id::text)::uuid);
end
$function$
