-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_refund_vouchers_require(p_workspace_id uuid, p_sale_id uuid, p_refunds jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_total bigint;
  v_voucher bigint;
  v_back bigint;
  v_back_other bigint;
  v_now bigint;
  v_now_other bigint;
begin
  select coalesce(sum(t.amount_minor), 0) into v_voucher from public.counter_tenders t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_sale_id and t.state = 'accepted' and t.kind = 'meal_voucher';
  select coalesce(sum((x ->> 'amount_minor')::bigint) filter (where x ->> 'kind' = 'meal_voucher'), 0),
         coalesce(sum((x ->> 'amount_minor')::bigint) filter (where x ->> 'kind' <> 'meal_voucher'), 0) into v_now, v_now_other
    from jsonb_array_elements(p_refunds) x;
  if v_voucher = 0 and v_now = 0 then return; end if;
  -- two corrections of one sale refunded at once: the second waits here and reads what the first gave back
  select r.total_minor into v_total from public.counter_receipts r where r.workspace_id = p_workspace_id and r.id = p_sale_id for update;
  select coalesce(sum(f.amount_minor) filter (where f.kind = 'meal_voucher'), 0), coalesce(sum(f.amount_minor) filter (where f.kind <> 'meal_voucher'), 0)
    into v_back, v_back_other
    from public.counter_refunds f join public.counter_receipts k on k.workspace_id = f.workspace_id and k.id = f.receipt_id
   where f.workspace_id = p_workspace_id and k.corrects_receipt_id = p_sale_id;
  if v_back + v_now > v_voucher then
    perform public.refuse('DKL08', jsonb_build_object('reason', 'refund_voucher', 'left', (v_voucher - v_back)::text),
      'more goes back to the vouchers than they paid');
  end if;
  if v_back_other + v_now_other > v_total - v_voucher then
    perform public.refuse('DKL08', jsonb_build_object('reason', 'refund_voucher_first', 'left', greatest(v_total - v_voucher - v_back_other, 0)::text),
      'what a voucher paid goes back to the voucher');
  end if;
end;
$function$
