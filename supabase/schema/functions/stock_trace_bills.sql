-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_bills(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pay boolean := public.stock_trace_may(p_workspace_id, 'payment');
  v_items jsonb;
  v_n int;
begin
  if not public.stock_trace_may(p_workspace_id, 'bill') then
    return jsonb_build_object('state', 'unavailable', 'items', '[]'::jsonb);
  end if;
  select count(*) into v_n from public.purchase_documents d
   where d.workspace_id = p_workspace_id and d.purchase_order_id = p_order_id;
  if v_n = 0 then
    return jsonb_build_object('state', 'not_linked', 'items', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(b.j order by b.ord, b.id), '[]'::jsonb) into v_items from (
    select d.id, d.created_datetime as ord, jsonb_build_object(
             'bill_id', d.id, 'kind', d.kind, 'state', d.state,
             'original_reference', d.original_reference, 'original_date', d.original_date,
             'due_on', d.due_on, 'currency', d.currency,
             'obligations', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'obligation_id', o.id, 'state', o.state, 'amount_cents', o.amount_cents,
                        'currency', o.currency, 'due_on', o.due_on,
                        'settlement', case when v_pay
                          then public.stock_trace_settlement(p_workspace_id, o.id)
                          else jsonb_build_object('state', 'unavailable', 'items', '[]'::jsonb) end)
                        order by o.created_datetime, o.id)
                 from (select * from public.purchase_obligations oo
                        where oo.workspace_id = p_workspace_id and oo.purchase_id = d.id
                        order by oo.created_datetime, oo.id limit 20) o), '[]'::jsonb),
             'obligations_truncated', (select count(*) > 20 from public.purchase_obligations oo
                                        where oo.workspace_id = p_workspace_id and oo.purchase_id = d.id)) as j
      from public.purchase_documents d
     where d.workspace_id = p_workspace_id and d.purchase_order_id = p_order_id
     order by d.created_datetime, d.id
     limit 50) b;
  return jsonb_build_object('state', 'listed', 'items', v_items, 'truncated', v_n > 50);
end;
$function$
