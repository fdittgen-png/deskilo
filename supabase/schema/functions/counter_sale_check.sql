-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_sale_check(p_workspace_id uuid, p_me uuid, p_receipt counter_receipts, p_card_minor bigint, p_paid boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
  v_message text;
  v_detail text;
  v_hint text;
  v_rest bigint;
  v_cash bigint;
  -- what the TSE signed, or failed to sign, for this draft: its answer about the amounts is then final
  v_final public.counter_tse_transactions;
begin
  select * into v_final from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt.id and t.draft_revision = p_receipt.revision and t.state in ('signed', 'failed');
  begin
    if p_card_minor > 0 then
      update public.counter_tenders set state = 'accepted', authorized_minor = amount_minor
       where receipt_id = p_receipt.id and kind = 'card' and state = 'requested';
      insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, offered_revision, resolved_at, recorded_by_member_id, authorized_minor)
      select p_workspace_id, p_receipt.id, coalesce(max(t.part), 0) + 1, 'card', p_card_minor, 'accepted', gen_random_uuid(), p_receipt.revision,
             public.business_now(p_workspace_id), p_me, p_card_minor
        from public.counter_tenders t where t.receipt_id = p_receipt.id;
    end if;
    select p_receipt.total_minor - coalesce(sum(t.amount_minor), 0) into v_rest
      from public.counter_tenders t where t.receipt_id = p_receipt.id and t.state = 'accepted';
    -- the rest is paid as it was signed, in cash up to what the signature says
    v_cash := least(greatest(v_rest, 0), coalesce((select round((a ->> 'amount')::numeric * 100) from jsonb_array_elements(v_final.signed_data -> 'amounts_per_payment_type') a
                                                    where a ->> 'payment_type' = 'CASH'), 0));
    perform public.counter_receipt_issue(p_workspace_id, p_me, gen_random_uuid(), p_receipt.id, p_receipt.revision,
      case when v_cash > 0 then jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', v_cash)) else '[]'::jsonb end
      || case when v_rest > v_cash then jsonb_build_array(jsonb_build_object('kind', 'other', 'amount_minor', v_rest - v_cash)) else '[]'::jsonb end, p_paid);
    -- the way out of the block: everything above is taken back
    perform public.refuse('DKL01', '{"reason": "sale_checked"}'::jsonb, 'this sale can be issued');
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    if v_state !~ '^DK' then raise; end if;
  end;
  if v_state = 'DKL01' and position('"sale_checked"' in v_detail) > 0 then
    return null;
  end if;
  -- a German sale is signed last, after the card: without its signature everything else was right, except the passes it
  -- hands out, which come after the signature and are asked here
  if v_final.id is null and v_state = 'DKL01' and position('"tse_unsigned"' in v_detail) > 0 then
    begin
      perform public.session_entitlements_sell(p_receipt);
      perform public.refuse('DKL01', '{"reason": "sale_checked"}'::jsonb, 'this sale can be issued');
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail, v_hint = pg_exception_hint;
      if v_state !~ '^DK' then raise; end if;
    end;
    if v_state = 'DKL01' and position('"sale_checked"' in v_detail) > 0 then
      return null;
    end if;
  end if;
  return jsonb_build_object('code', v_state, 'message', v_message, 'detail', v_detail, 'hint', v_hint);
end;
$function$
