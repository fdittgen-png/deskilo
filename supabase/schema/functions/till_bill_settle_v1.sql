-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_settle_v1(p_cash_entry_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.counter_cash_entries := public.till_bill_entry(p_cash_entry_id, p_request_id);
  v_me uuid;
  v_done jsonb;
  v_digest text;
  v_block text;
begin
  select m.id into v_me from public.members m where m.workspace_id = e.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_digest := md5(v_me::text || e.id::text);
  v_done := public.purchase_request_begin(e.workspace_id, p_request_id, 'till_bill_settle', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if public.till_bill_left(e) <= 0 then
    perform public.refuse('DKD01', '{"reason": "already_recorded"}'::jsonb, 'this paid-out is already recorded for its bill');
  end if;
  v_block := public.till_bill_block(e, v_me);
  if v_block is not null then
    perform public.refuse(case v_block when 'period_closed' then 'DKB08' when 'held' then 'DKX10' else 'DKG11' end, jsonb_build_object('reason', v_block),
      case v_block
        when 'not_approved' then 'this bill is not approved yet: have it approved first'
        when 'held' then 'this payable is held until a person who approves expenses releases it'
        when 'currency' then 'the bill is in another currency than the till: record its payment by hand'
        when 'paid' then 'nothing remains of this bill: link the payment that was recorded, or reverse it first'
        when 'other_person' then 'another person must record this payment'
        when 'period_closed' then 'the money left the drawer in a closed period of the books: reopen the period first'
        else 'this bill is not open' end);
  end if;
  return public.purchase_request_end(e.workspace_id, p_request_id, 'till_bill_settle', v_digest,
    public.till_bill_settle(e, v_me, p_request_id) || '{"replayed": false}'::jsonb);
end;
$function$
