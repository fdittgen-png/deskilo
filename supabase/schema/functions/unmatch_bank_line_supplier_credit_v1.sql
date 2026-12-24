-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_supplier_credit_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  v_refunds uuid[];
  v_credits uuid[];
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then
    perform public.refuse('DKN01', null, 'you may not do this for the bank statements');
  end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  perform public.command_actor(v_ws, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_refund', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select array_agg(r.id order by r.supplier_credit_id, r.id), array_agg(distinct r.supplier_credit_id)
    into v_refunds, v_credits
    from public.purchase_supplier_refunds r
   where r.line_id = v_line.id and r.original_refund_id is null
     and not exists (select 1 from public.purchase_supplier_refunds b where b.original_refund_id = r.id);
  if v_refunds is null then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_refund"}'::jsonb, 'this movement carries no refund of a supplier');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'refund'),
      'this refund is dated inside a closed period of the books');
  end if;

  insert into public.purchase_supplier_refunds
    (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, original_refund_id, reason, request_id, actor_member_id)
  select r.workspace_id, r.supplier_credit_id, r.line_id, -r.amount_cents, r.received_on, r.id, v_reason, p_request_id, v_me
    from public.purchase_supplier_refunds r where r.id = any(v_refunds) order by r.supplier_credit_id, r.id;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_refund', v_digest,
    public.bank_line_refund_answer(v_line.id, v_credits));
end;
$function$
