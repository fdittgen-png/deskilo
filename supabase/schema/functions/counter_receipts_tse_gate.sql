-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipts_tse_gate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_regime text;
  v_tx public.counter_tse_transactions;
  v_paid jsonb;
  v_outage public.counter_tse_outages;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id;
  v_regime := coalesce(public.setting_value(new.workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_country is distinct from 'DE' or v_regime <> 'register_required' then return new; end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.draft_revision = old.revision
     and t.state in ('signed', 'failed');
  -- what the tenders pay, per payment type, as the transaction signed it
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', new.currency) order by p.payment_type), '[]'::jsonb)
    into v_paid
    from (select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end payment_type, sum(t.amount_minor)::bigint amount
            from public.counter_tenders t where t.workspace_id = new.workspace_id and t.receipt_id = new.id
           group by 1) p;
  -- signed is what is final: the same amounts per payment type and per VAT rate, from the lines as they are now
  if v_tx.id is null or v_tx.signed_data -> 'amounts_per_payment_type' <> v_paid
     or v_tx.signed_data -> 'amounts_per_vat_rate' <> public.counter_tse_vat_amounts(new.workspace_id, new.id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', v_country),
      'a German sale is final once the TSE signed it, or with its outage recorded');
  end if;
  -- a signature is not the whole lifecycle: no other transaction of this sale may still be open
  if exists (select 1 from public.counter_tse_transactions t
              where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.id <> v_tx.id
                and t.state in ('requested', 'unknown') and t.close_reason is null) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_open', 'operation', 'sign_fiscal', 'country', v_country),
      'another TSE transaction of this sale is still open');
  end if;
  -- a failure is the outage procedure until its cutoff: the receipt carries the failure and when the outage started
  if v_tx.state = 'failed' then
    select * into v_outage from public.counter_tse_outages o where o.workspace_id = new.workspace_id and o.id = v_tx.outage_id;
    perform public.counter_tse_outage_require(new.workspace_id, v_outage.till_id);
  end if;
  new.frozen := new.frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx)
    || case when v_outage.id is not null then jsonb_build_object('outage_started_at', v_outage.started_at) else '{}'::jsonb end);
  return new;
end;
$function$
