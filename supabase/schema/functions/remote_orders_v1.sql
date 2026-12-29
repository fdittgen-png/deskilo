-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_orders_v1(p_workspace_id uuid, p_document_id uuid DEFAULT NULL::uuid, p_documents uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sides text[] := public.remote_order_sides(p_workspace_id);
begin
  if public.mcp_is_delegated() or cardinality(v_sides) = 0 then
    raise exception 'not allowed to read the orders with other servers' using errcode = 'DKN01';
  elsif cardinality(p_documents) > 200 then
    raise exception 'the orders of at most 200 documents are read at once' using errcode = 'DKU07';
  end if;
  if p_document_id is not null or p_documents is not null then
    return coalesce((select jsonb_agg(public.remote_order_json(o) order by o.created_datetime desc, o.id)
      from public.remote_orders o where o.workspace_id = p_workspace_id and o.side = any (v_sides)
       and (p_document_id is null or p_document_id in (o.purchase_order_id, o.sales_order_id))
       and (p_documents is null or o.purchase_order_id = any (p_documents) or o.sales_order_id = any (p_documents))), '[]');
  end if;
  return coalesce((select jsonb_agg(public.remote_order_json(x.o) order by x.since, (x.o).created_datetime desc, (x.o).id)
    from (select o, public.remote_order_waits_since(o) as since,
                 row_number() over (partition by public.remote_order_waits_since(o) is null order by o.created_datetime desc, o.id) as place
            from public.remote_orders o where o.workspace_id = p_workspace_id and o.side = any (v_sides)) x
   where x.since is not null or x.place <= 100), '[]');
end;
$function$
