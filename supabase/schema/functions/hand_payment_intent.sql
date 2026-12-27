-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.hand_payment_intent(p_intent uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
begin
  select * into v_intent from public.payment_intents where id = p_intent for update;
  if v_intent.id is null or v_intent.status <> 'created' then return false; end if;
  -- A withdrawn claim is never handed, not even again: its invoices may be
  -- in another payment by now.
  if v_intent.claim_withdrawn_at is not null then return false; end if;
  if v_intent.claimed_invoice_ids is not null then
    perform 1 from public.invoices i
     where i.id = any (v_intent.claimed_invoice_ids)
       and i.workspace_id = v_intent.workspace_id and public.member_same_person(i.member_id, v_intent.member_id)
     order by i.id for update;
    if public.payment_claim_charge_state(v_intent) is distinct from 'ready' then return false; end if;
  end if;
  if v_intent.handed_at is not null then return true; end if;
  if v_intent.claimed_invoice_ids is not null then
    perform 1 from public.invoices i
     where i.id = any (v_intent.claimed_invoice_ids)
       and i.workspace_id = v_intent.workspace_id and public.member_same_person(i.member_id, v_intent.member_id)
     order by i.id for update;
    if v_intent.created_at <= clock_timestamp() - public.payment_resend_window(v_intent.provider) then
      return false;
    end if;
  end if;
  update public.payment_intents set handed_at = clock_timestamp() where id = p_intent;
  return true;
end;
$function$
