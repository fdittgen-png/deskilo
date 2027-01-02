-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_till_cards_v1(p_line_id uuid, p_reason text, p_request_id uuid)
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
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_till_cards', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  v_ids := array(select m.id from public.till_card_matches m
                  where m.line_id = v_line.id and m.original_match_id is null
                    and not exists (select 1 from public.till_card_matches b where b.original_match_id = m.id));
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_card_days"}'::jsonb, 'this movement carries no card takings');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'till_cards'),
      'this movement is dated inside a closed period of the books');
  end if;
  insert into public.till_card_matches (workspace_id, till_id, day, kind, line_id, amount_cents, received_on, fee_entry_id, original_match_id, reason, request_id, actor_member_id)
  select m.workspace_id, m.till_id, m.day, m.kind, m.line_id, -m.amount_cents, m.received_on, m.fee_entry_id, m.id, v_reason, p_request_id, v_me
    from public.till_card_matches m where m.id = any (v_ids) order by m.day, m.id;
  for v_fee in select distinct m.fee_entry_id from public.till_card_matches m where m.id = any (v_ids) and m.fee_entry_id is not null order by 1 loop
    perform public.unbook_bank_line_v1(v_line.id, v_reason, md5(p_request_id::text || v_fee::text)::uuid, v_fee);
  end loop;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_till_cards', v_digest, public.bank_line_till_answer(v_line.id));
end;
$function$
