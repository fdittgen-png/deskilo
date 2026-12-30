-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tender_request_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_kind text, p_amount_minor bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_part int;
  v_tender public.counter_tenders;
  v_held bigint;
  v_no jsonb;
  v_result jsonb;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or p_kind is distinct from 'card' or p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'an authorization is asked with a request id, a card and an amount' using errcode = 'DKL06', detail = 'tender_amount';
  end if;
  v_digest := md5(p_receipt_id::text || '|' || p_kind || '|' || p_amount_minor::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_tender_request', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  perform public.counter_commissioning_require(p_workspace_id, s.till_id, s.app_release, 'reconcile_tender')
     from public.counter_till_sessions s where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'unknown') then
    raise exception 'an authorization of this sale is unknown: ask the provider about it, do not ask again' using errcode = 'DKL11';
  end if;
  select coalesce(sum(t.amount_minor), 0) into v_held from public.counter_tenders t where t.receipt_id = v_rec.id and t.state in ('requested', 'accepted');
  if v_held + p_amount_minor > coalesce(v_rec.total_minor, 0) then
    raise exception 'the tenders would exceed the total' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
  -- the sale is asked before the card is: what the finalize would refuse is said now, in the same words
  if not exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'accepted')
                    and t.offered_revision = v_rec.revision) then
    perform public.counter_products_keep(v_rec.id);
  end if;
  v_no := public.counter_sale_check(p_workspace_id, v_me, v_rec, p_amount_minor, public.counter_sale_paid(v_rec.id));
  if v_no is not null then
    raise exception '%', v_no ->> 'message' using errcode = v_no ->> 'code', detail = coalesce(v_no ->> 'detail', ''), hint = coalesce(v_no ->> 'hint', '');
  end if;
  select coalesce(max(t.part), 0) + 1 into v_part from public.counter_tenders t where t.receipt_id = v_rec.id;
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, provider_key, request_id, offered_revision, recorded_by_member_id)
  values (p_workspace_id, v_rec.id, v_part, 'card', p_amount_minor, 'requested', public.counter_tender_key(p_workspace_id), p_request_id, v_rec.revision, v_me)
  returning * into v_tender;
  v_result := jsonb_build_object('tender_id', v_tender.id, 'part', v_part, 'state', 'requested', 'provider_key', v_tender.provider_key,
                                 'amount_minor', p_amount_minor, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_tender_request', v_digest, v_result);
end;
$function$
