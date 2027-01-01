-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_recorded_v1(p_line_id uuid, p_reason text, p_request_id uuid)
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
  v_ids uuid[];
  v_fee uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_recorded_payments', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  v_ids := array(select r.id from public.bank_line_recorded_parts r
                  where r.line_id = v_line.id and r.original_part_id is null
                    and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id));
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_recorded_payments"}'::jsonb, 'this movement holds no payment recorded by hand');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'recorded_payments'),
      'this movement is dated inside a closed period of the books');
  end if;
  insert into public.bank_line_recorded_parts (workspace_id, line_id, payment_ledger_id, fee_purchase_id, amount_cents, fee_entry_id, original_part_id, reason, request_id, actor_member_id)
  select r.workspace_id, r.line_id, r.payment_ledger_id, r.fee_purchase_id, -r.amount_cents, r.fee_entry_id, r.id, v_reason, p_request_id, v_me
    from public.bank_line_recorded_parts r where r.id = any (v_ids) order by r.id;
  select r.fee_entry_id into v_fee from public.bank_line_recorded_parts r where r.id = any (v_ids) and r.fee_entry_id is not null limit 1;
  if v_fee is not null then
    perform public.unbook_bank_line_v1(v_line.id, v_reason, md5(p_request_id::text || v_fee::text)::uuid, v_fee);
  end if;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_recorded_payments', v_digest, public.bank_line_recorded_answer(v_line.id));
end;
$function$
