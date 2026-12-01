-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_provider_fee_v1(p_provider text, p_order_id text, p_fee_cents bigint, p_net_cents bigint, p_currency text, p_transaction_id text)
 RETURNS payment_intents
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
  v_currency text := upper(coalesce(p_currency, ''));
begin
  if p_fee_cents is null or p_net_cents is null or p_fee_cents < 0 or coalesce(p_transaction_id, '') = '' then
    raise exception 'a provider fee needs its amount, its net and the provider''s transaction';
  end if;
  select * into v_intent from public.payment_intents
   where provider = p_provider and order_id = p_order_id
   for update;
  if v_intent.id is null then raise exception 'unknown payment'; end if;
  -- In the payment's own currency the provider's split adds up to it.
  if v_currency = v_intent.currency and p_net_cents + p_fee_cents <> v_intent.amount_cents then
    raise exception 'the provider''s net and fee do not add up to the payment';
  end if;
  if v_intent.provider_fee_cents is not null then
    if (v_intent.provider_fee_cents, v_intent.provider_net_cents, v_intent.provider_fee_currency,
        v_intent.provider_transaction_id)
       is distinct from (p_fee_cents, p_net_cents, v_currency, p_transaction_id) then
      raise exception 'the provider reported another fee for this payment';
    end if;
    return v_intent;
  end if;
  update public.payment_intents
     set provider_fee_cents = p_fee_cents,
         provider_net_cents = p_net_cents,
         provider_fee_currency = v_currency,
         provider_transaction_id = p_transaction_id
   where id = v_intent.id
  returning * into v_intent;
  return v_intent;
end;
$function$
