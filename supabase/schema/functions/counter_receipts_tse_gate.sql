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
  new.frozen := new.frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx));
  return new;
end;
$function$
