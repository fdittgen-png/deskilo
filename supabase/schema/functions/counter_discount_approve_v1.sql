-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_discount_approve_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision integer, p_item_id uuid, p_discount_percent text, p_approver_member_id uuid, p_pin text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_pct numeric;
  v_answer text;
  v_id uuid;
  v_qty numeric;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_discount_percent, '') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  v_pct := p_discount_percent::numeric;
  if v_pct <= 0 or v_pct > 100 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  -- the approval is for the sale the till shows: one that changed meanwhile is asked again
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the approval covers the quantity the sale holds of the item now, never more
  select sum(l.quantity) into v_qty from public.counter_receipt_lines l where l.receipt_id = v_rec.id and l.item_id = p_item_id;
  if v_qty is null or v_qty <= 0 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
  end if;
  v_answer := public.counter_approver_answer(p_workspace_id, p_approver_member_id, 'approveCounterDiscounts', p_pin);
  if v_answer in ('not_allowed', 'locked') then
    return jsonb_build_object('ok', false, 'reason', v_answer);
  end if;
  insert into public.counter_discount_approvals (workspace_id, receipt_id, receipt_revision, item_id, discount_percent,
                                                 quantity, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, v_rec.id, v_rec.revision, p_item_id, v_pct, v_qty, p_approver_member_id, v_me, v_answer)
  returning id into v_id;
  if v_answer <> 'approved' then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$function$
