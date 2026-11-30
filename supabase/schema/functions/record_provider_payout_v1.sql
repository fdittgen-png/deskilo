-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_provider_payout_v1(p_workspace_id uuid, p_provider text, p_payout_id text, p_amount_cents bigint, p_currency text, p_arrival_date date, p_status text, p_transaction_ids text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_payout public.provider_payouts;
  v_linked int;
  v_net bigint;
  v_taken int;
begin
  insert into public.provider_payouts (workspace_id, provider, payout_id, amount_cents, currency, arrival_date, status)
  values (p_workspace_id, p_provider, p_payout_id, p_amount_cents, upper(p_currency), p_arrival_date, p_status)
  on conflict (workspace_id, provider, payout_id) do update
     set status = excluded.status,
         arrival_date = coalesce(excluded.arrival_date, provider_payouts.arrival_date)
   where provider_payouts.amount_cents = excluded.amount_cents
     and provider_payouts.currency = excluded.currency
  returning * into v_payout;
  if v_payout.id is null then
    raise exception 'the provider reported this payout with another amount';
  end if;
  -- A payment belongs to one payout: one already carried elsewhere stays there.
  select count(*) into v_taken from public.payment_intents
   where workspace_id = p_workspace_id and provider = p_provider
     and provider_transaction_id = any(coalesce(p_transaction_ids, '{}'))
     and payout_id <> '' and payout_id <> p_payout_id;
  if v_taken > 0 then
    raise exception 'a payment of this payout is carried by another one';
  end if;
  update public.payment_intents
     set payout_id = p_payout_id
   where workspace_id = p_workspace_id and provider = p_provider
     and provider_transaction_id = any(coalesce(p_transaction_ids, '{}'))
     and payout_id = '';
  select count(*), coalesce(sum(provider_net_cents), 0) into v_linked, v_net
    from public.payment_intents
   where workspace_id = p_workspace_id and provider = p_provider and payout_id = p_payout_id;
  return jsonb_build_object(
    'payout', v_payout.id,
    'payments', v_linked,
    'net_cents', v_net,
    'reconciled', v_net = p_amount_cents and upper(p_currency) = all(
      select provider_fee_currency from public.payment_intents
       where workspace_id = p_workspace_id and provider = p_provider and payout_id = p_payout_id));
end;
$function$
