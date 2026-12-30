-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_online_payment(p_provider text, p_order_id text, p_capture_id text, p_amount_cents integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
  v_ledger uuid;
  v_claim_open boolean;
  v_on date;
  v_period text;
begin
  select * into v_intent from public.payment_intents
    where provider = p_provider and order_id = p_order_id
    for update;
  if v_intent.id is null then
    raise exception 'unknown payment intent %/%', p_provider, p_order_id using errcode = 'P0001';
  end if;
  if v_intent.status in ('captured', 'reversed') then return; end if;
  if p_amount_cents is not null and p_amount_cents <> v_intent.amount_cents then
    raise exception 'captured amount % does not match the intent (%)', p_amount_cents, v_intent.amount_cents using errcode = 'P0001';
  end if;
  v_claim_open := public.payment_intent_claim_open(v_intent);
  if v_intent.allocation_mode = 'explicit' then
    v_on := public.workspace_today(v_intent.workspace_id);
    v_period := to_char(v_on, 'YYYY-MM');
  else
    v_period := v_intent.period;
  end if;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period,
                                     occurred_on, allocation_mode)
  values (v_intent.workspace_id, v_intent.member_id, 'credit', 'payment', v_intent.amount_cents,
          p_provider || ' online payment', v_period, v_on, v_intent.allocation_mode)
  returning id into v_ledger;
  update public.payment_intents
     set status = 'captured', capture_id = p_capture_id, ledger_entry_id = v_ledger
   where public.payment_intents.id = v_intent.id;
  if v_claim_open then
    update public.payment_intents
       set claim_outcome = public.apply_payment_claim(v_ledger, v_intent.claimed_invoice_ids,
             v_intent.member_id, v_intent.id, v_intent.currency)
     where public.payment_intents.id = v_intent.id;
  end if;
  perform public.payment_follows_adjustments(v_intent.id);
end;
$function$
