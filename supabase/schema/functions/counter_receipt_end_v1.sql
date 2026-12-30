-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_end_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_reference text, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_ref text := btrim(coalesce(p_reference, ''));
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_sum bigint;
  v_second jsonb := '{}'::jsonb;
  v_at timestamptz := public.business_now(p_workspace_id);
  v_tx uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null or char_length(v_ref) not between 1 and 200 then
    perform public.refuse('DKL02', '{"reason": "give_back_reference"}'::jsonb,
      'a card payment given back is recorded with the reference on the slip of the terminal');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || v_ref);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_receipt_end', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'sale' or v_rec.state not in ('draft', 'ended') then
    perform public.refuse('DKL04', '{"reason": "not_hanging"}'::jsonb, 'this receipt is issued or unknown: money of an issued receipt is given back by a correction');
  end if;
  v_sum := public.counter_card_to_give_back(v_rec.id);
  if v_sum = 0 then
    perform public.refuse('DKL11', '{"reason": "nothing_to_give_back"}'::jsonb, 'no card payment of this sale waits to be given back');
  end if;
  -- what the TSE signed is a sale: it gets its receipt and is corrected, and ends here only when it can get none
  if v_rec.state = 'draft' and exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_workspace_id
       and t.receipt_id = v_rec.id and t.draft_revision = v_rec.revision and t.state in ('signed', 'failed'))
     and public.counter_paid_sale_refusal(v_me, v_rec) is null then
    perform public.refuse('DKL03', '{"reason": "tse_final"}'::jsonb, 'this sale is signed: finish it, then give the money back by a correction');
  end if;
  if coalesce(public.setting_value(p_workspace_id, 'counter.refund_second_person') #>> '{}', 'off') <> 'off' then
    perform pg_advisory_xact_lock(hashtextextended('counter-refund-sale:' || v_rec.id::text, 0));
    v_second := public.counter_second_person(p_workspace_id, v_me, 'refund', v_rec.id, p_request_id, v_sum, v_sum, p_approval_id);
  end if;
  update public.counter_tenders set given_back_at = v_at, given_back_by_member_id = v_me, given_back_ref = v_ref,
         reconciliation = case when reconciliation = 'needed' then 'done' else reconciliation end
   where receipt_id = v_rec.id and kind = 'card' and state = 'accepted' and given_back_at is null;
  if v_rec.state = 'draft' then
    -- the German transaction ends as that of a sale cancelled before its payment
    update public.counter_tse_transactions set close_reason = 'cancelled'
     where workspace_id = p_workspace_id and receipt_id = v_rec.id and state in ('requested', 'unknown') and close_reason is null
    returning tx_id into v_tx;
    update public.counter_receipts set state = 'ended' where id = v_rec.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_receipt_end', v_digest,
    jsonb_build_object('receipt_id', v_rec.id, 'state', 'ended', 'currency', v_rec.currency, 'given_back_minor', v_sum, 'given_back_at', v_at,
      'given_back_by_member_id', v_me, 'reference', v_ref, 'recorded_only', true, 'replayed', false)
    || case when v_tx is null then '{}'::jsonb else jsonb_build_object('tse', jsonb_build_object('receipt_id', v_rec.id, 'tx_id', v_tx, 'action', 'cancel')) end
    || public.counter_second_person_told(v_second));
end;
$function$
