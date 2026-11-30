-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_copy_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text := md5(coalesce(p_receipt_id::text, ''));
  v_done jsonb;
  v_no int;
begin
  v_me := public.command_actor(p_workspace_id, 'issueInvoices', 'counterReceipts', 'not allowed to work the counter',
    'counter receipts are off in this business', 'DKG01');
  if p_request_id is null then
    perform public.refuse('DKL02', '{"reason": "request"}'::jsonb, 'a copy is printed under a request id');
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'counter_receipt_copy', v_digest);
  if v_done is not null then
    return v_done || '{"replayed": true}'::jsonb;
  end if;
  if not exists (select 1 from public.counter_receipts r
                  where r.id = p_receipt_id and r.workspace_id = p_workspace_id and r.state = 'finalized') then
    raise exception 'only a finalized receipt of this business has copies' using errcode = 'DKL04', detail = '{"reason": "receipt"}';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('counter_receipt_copy:' || p_receipt_id::text, 0));
  select coalesce(max(c.copy_no), 0) + 1 into v_no from public.counter_receipt_copies c
   where c.workspace_id = p_workspace_id and c.receipt_id = p_receipt_id;
  insert into public.counter_receipt_copies (workspace_id, receipt_id, copy_no, actor_member_id, request_id)
  values (p_workspace_id, p_receipt_id, v_no, v_me, p_request_id);
  return public.request_finish(p_workspace_id, p_request_id, 'counter_receipt_copy', v_digest,
    jsonb_build_object('receipt_id', p_receipt_id, 'copy_no', v_no)) || '{"replayed": false}'::jsonb;
end
$function$
