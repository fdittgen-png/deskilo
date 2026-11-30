-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_purchase(p_workspace_id uuid, p_movement_id uuid, p_receipt_line_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a public.stock_receipt_allocations;
  v_line uuid;
  v_receipt public.purchase_order_receipts;
  v_order public.purchase_orders;
begin
  if not public.stock_trace_may(p_workspace_id, 'order') then
    return jsonb_build_object('state', 'unavailable');
  end if;
  select * into a from public.stock_receipt_allocations
   where workspace_id = p_workspace_id and movement_id = p_movement_id;
  v_line := coalesce(a.receipt_line_id, p_receipt_line_id);
  if v_line is null then
    return jsonb_build_object('state', 'not_linked');
  end if;
  select r.* into v_receipt from public.purchase_order_receipt_lines l
    join public.purchase_order_receipts r on r.id = l.receipt_id and r.workspace_id = l.workspace_id
   where l.id = v_line and l.workspace_id = p_workspace_id;
  if v_receipt.id is null then
    return jsonb_build_object('state', 'not_linked');
  end if;
  select * into v_order from public.purchase_orders
   where id = v_receipt.order_id and workspace_id = p_workspace_id;
  return jsonb_build_object(
    'state', 'linked',
    'receipt', jsonb_build_object('receipt_id', v_receipt.id, 'received_on', v_receipt.received_on,
                                  'receipt_line_id', v_line),
    -- what the order said when the goods were put away is kept with the allocation
    'order', jsonb_build_object(
      'order_id', v_order.id, 'reference', coalesce(nullif(a.order_reference, ''), v_order.reference),
      'state', v_order.state, 'currency', v_order.currency,
      'supplier_name', coalesce(nullif(a.supplier_name, ''),
        (select s.name from public.suppliers s where s.id = v_order.supplier_id and s.workspace_id = p_workspace_id), '')),
    'bills', public.stock_trace_bills(p_workspace_id, v_order.id));
end;
$function$
