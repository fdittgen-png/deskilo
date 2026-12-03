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
  v_conn public.counter_tse_connections;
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
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.draft_revision = v_rec.revision;
  if v_tx.id is null then
    -- what is signed: the amounts per VAT rate of the draft's lines, and per payment type of the tenders it will take
    select min(l.vat_percent) filter (where public.counter_tse_vat_rate(l.vat_percent) is null) into v_unnamed
      from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent from public.counter_receipt_lines x
             where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id) l;
    if v_unnamed is not null then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'tse_vat_rate', 'vat_percent', trim_scale(v_unnamed)::text),
        'the TSE knows no such VAT rate');
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('vat_rate', public.counter_tse_vat_rate(r.vat_percent),
                                                 'amount', public.counter_tse_amount(r.gross)) order by r.vat_percent desc), '[]'::jsonb)
      into v_vat
      from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent, sum(x.gross_minor)::bigint gross
              from public.counter_receipt_lines x where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id
             group by 1) r;
    if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0
       or exists (select 1 from jsonb_array_elements(p_tenders) e
                   where coalesce(e ->> 'kind', '') not in ('cash', 'card', 'other')
                      or coalesce(e ->> 'amount_minor', '') !~ '^[0-9]{1,15}$' or (e ->> 'amount_minor')::bigint <= 0) then
      perform public.refuse('DKL02', '{"reason": "tse_tenders"}'::jsonb, 'a sale is signed with the tenders it takes');
    end if;
    select sum((e ->> 'amount_minor')::bigint) into v_sum from jsonb_array_elements(p_tenders) e;
    select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                                 'currency_code', v_rec.currency) order by p.payment_type), '[]'::jsonb)
      into v_pay
      from (select case when e ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end payment_type,
                   sum((e ->> 'amount_minor')::bigint)::bigint amount
              from jsonb_array_elements(p_tenders) e group by 1) p;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                               'tendered_minor', v_sum))
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', v_tx.receipt_id, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data - 'tendered_minor')),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$function$
