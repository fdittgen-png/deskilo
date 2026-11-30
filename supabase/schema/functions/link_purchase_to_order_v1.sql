-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.link_purchase_to_order_v1(p_workspace_id uuid, p_purchase_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.purchase_documents;
  v_order public.purchase_orders;
begin
  perform public.purchase_order_actor(p_workspace_id);
  select * into v_doc from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if v_doc.id is null then raise exception 'unknown purchase' using errcode = '22023'; end if;
  if v_doc.kind <> 'bill' or v_doc.state <> 'draft' then
    raise exception 'only a draft supplier bill names its order' using errcode = '22023';
  end if;
  if p_order_id is not null then
    select * into v_order from public.purchase_orders
     where id = p_order_id and workspace_id = p_workspace_id;
    if v_order.id is null then raise exception 'unknown purchase order' using errcode = '22023'; end if;
    if v_order.state in ('draft', 'cancelled') then
      raise exception 'a bill charges an order that was sent' using errcode = '22023';
    end if;
    if v_doc.supplier_id is not null and v_doc.supplier_id <> v_order.supplier_id then
      raise exception 'the order is to another supplier' using errcode = '22023';
    end if;
  end if;
  update public.purchase_documents set purchase_order_id = p_order_id where id = v_doc.id;
  return jsonb_build_object('purchase_id', v_doc.id, 'purchase_order_id', p_order_id);
end;
$function$
