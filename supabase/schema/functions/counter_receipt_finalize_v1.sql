-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_finalize_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_paid boolean;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or coalesce(jsonb_typeof(p_tenders), '') <> 'array' then
    perform public.refuse('DKL02', null, 'a receipt is finalized with a request id, its revision and its tenders');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_expected_revision::text, '') || '|' || p_tenders::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_finalize', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the receipt first: an answer of the terminal still being written is seen, or waits for this sale
  perform 1 from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  v_paid := exists (select 1 from public.counter_tenders t where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id
                       and t.kind = 'card' and t.state = 'accepted');
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_finalize', v_digest,
    public.counter_receipt_issue(p_workspace_id, v_me, p_request_id, p_receipt_id, p_expected_revision, p_tenders, v_paid));
end;
$function$
