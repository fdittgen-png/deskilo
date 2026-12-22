-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_orders_v1(p_workspace_id uuid, p_status text DEFAULT NULL::text, p_counts boolean DEFAULT false, p_type text DEFAULT NULL::text, p_late boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_orders jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if p_status is not null and p_status not in ('draft', 'confirmed', 'invoiced', 'cancelled') then
    raise exception 'an order is draft, confirmed, invoiced or cancelled' using errcode = 'DKQ06', detail = 'status';
  end if;
  if p_type is not null and p_type not in ('sales', 'return', 'project', 'retail') then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  v_orders := coalesce((select jsonb_agg(public.customer_order_json(o) order by o.created_datetime desc, o.id)
                          from public.customer_orders o
                         where o.workspace_id = p_workspace_id and (p_status is null or o.status = p_status)
                           and (p_type is null or o.order_type = p_type)
                           -- goods left to deliver past their day
                           and (p_late is not true or public.customer_order_late(o))),
                       '[]'::jsonb);
  if p_counts is not true then
    return v_orders;
  end if;
  return jsonb_build_object('orders', v_orders, 'counts', (
    select jsonb_build_object(
             'draft', count(*) filter (where o.status = 'draft'),
             'confirmed', count(*) filter (where o.status = 'confirmed'),
             'invoiced', count(*) filter (where o.status = 'invoiced'),
             'cancelled', count(*) filter (where o.status = 'cancelled'))
      from public.customer_orders o
     where o.workspace_id = p_workspace_id and (p_type is null or o.order_type = p_type)));
end;
$function$
