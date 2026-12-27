-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_rest_preview_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_left numeric;
  v_delivered numeric;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders where id = p_order_id and workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.order_type = 'return' then raise exception 'a return order delivers no goods' using errcode = 'DKQ11'; end if;
  if v_o.closed_at is not null then
    raise exception 'the rest of this order is closed' using errcode = 'DKQ16', detail = 'closed';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'the whole order is invoiced: it keeps its rest' using errcode = 'DKQ16', detail = 'invoiced';
  end if;
  if v_o.status <> 'confirmed' then raise exception 'only a confirmed order has a rest to close' using errcode = 'DKQ03'; end if;
  v_rev := public.customer_order_in_force(v_o.id);
  if v_rev.revision is distinct from p_revision then
    raise exception 'the order changed since it was read' using errcode = 'DKQ02';
  end if;
  select sum(g.quantity_left), sum((e ->> 'quantity')::numeric - g.quantity_left) into v_left, v_delivered
    from jsonb_array_elements(v_rev.lines) e join public.order_goods_left(v_o.id) g on g.line_id = e ->> 'line_id';
  if coalesce(v_left, 0) = 0 then
    raise exception 'everything was delivered: there is no rest to close' using errcode = 'DKQ16', detail = 'nothing_left';
  end if;
  if v_delivered = 0 then
    raise exception 'nothing was delivered yet: cancel the order' using errcode = 'DKQ16', detail = 'nothing_delivered';
  end if;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision,
    'currency', public.customer_order_revision_currency(v_rev),
    'total_before', (v_rev.frozen #>> '{totals,total_cents}')::bigint,
    'total_after', (public.customer_order_rest_worked(v_actor, v_o, v_rev) #>> '{result,total_cents}')::bigint);
end;
$function$
