-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_begin_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_till uuid;
  v_tx public.counter_tse_transactions;
  v_vat jsonb;
  v_pay jsonb;
  v_unnamed numeric;
  v_sum bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  select * into v_rec from public.counter_receipts r where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    perform public.refuse('DKL04', '{"reason": "tse_draft"}'::jsonb, 'a sale is signed while it is a draft');
  end if;
  if v_rec.revision <> p_expected_revision then
    perform public.refuse('DKL10', jsonb_build_object('reason', 'revision', 'revision', v_rec.revision), 'the draft moved');
  end if;
  select s.till_id into v_till from public.counter_till_sessions s
   where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if v_till is null then
    perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'a sale is signed at the till of its session');
  end if;
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.draft_revision = v_rec.revision
     and t.state in ('signed', 'failed');
  if v_tx.id is not null then
    return public.counter_tse_tx_brief(v_tx);
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
     and t.close_reason is null
     for update;
  -- asked already: the tenders first asked stand until the outcome
  if v_tx.state = 'unknown' or v_tx.tendered_at is not null then
    return public.counter_tse_tx_brief(v_tx);
  end if;
  if v_tx.id is null and exists (select 1 from public.counter_tse_transactions t
                                  where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id
                                    and t.draft_revision = v_rec.revision) then
    perform public.refuse('DKL03', '{"reason": "tse_closing"}'::jsonb, 'this sale''s transaction was closed at this revision: a change of the basket starts the next one');
  end if;
  -- what is signed: the amounts per VAT rate of the draft's lines, and per payment type of the tenders it will take
  select min(l.vat_percent) filter (where public.counter_tse_vat_rate(l.vat_percent) is null) into v_unnamed
    from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent from public.counter_receipt_lines x
           where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id) l;
  if v_unnamed is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'tse_vat_rate', 'vat_percent', trim_scale(v_unnamed)::text),
      'the TSE knows no such VAT rate');
  end if;
  v_vat := public.counter_tse_vat_amounts(p_workspace_id, p_receipt_id);
  if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0
     or exists (select 1 from jsonb_array_elements(p_tenders) e
                 where coalesce(e ->> 'kind', '') not in ('cash', 'card', 'meal_voucher', 'other')
                    or coalesce(e ->> 'amount_minor', '') !~ '^[0-9]{1,15}$' or (e ->> 'amount_minor')::bigint <= 0) then
    perform public.refuse('DKL02', '{"reason": "tse_tenders"}'::jsonb, 'a sale is signed with the tenders it takes');
  end if;
  select sum((e ->> 'amount_minor')::bigint) into v_sum from jsonb_array_elements(p_tenders) e;
  -- what is paid is what the lines amount to: the TSE signs one sale, never a part of it
  if v_sum <> coalesce((select sum(x.gross_minor) from public.counter_receipt_lines x
                         where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id), 0) then
    perform public.refuse('DKL06', '{"reason": "tender_sum"}'::jsonb, 'the tenders pay what the sale amounts to');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', v_rec.currency) order by p.payment_type), '[]'::jsonb)
    into v_pay
    from (select case when e ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end payment_type,
                 sum((e ->> 'amount_minor')::bigint)::bigint amount
            from jsonb_array_elements(p_tenders) e group by 1) p;
  if v_tx.id is null then
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data, started_at, tendered_at)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                               'tendered_minor', v_sum), now(), now()) -- real time: the signing unit has its own clock
    returning * into v_tx;
  else
    update public.counter_tse_transactions set draft_revision = v_rec.revision, tendered_at = now(), -- real time: the signing unit has its own clock
           signed_data = jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                                            'tendered_minor', v_sum)
     where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_tx_brief(v_tx);
end;
$function$
