-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_with_customer_v1(p_workspace_id uuid, p_member_id uuid DEFAULT NULL::uuid, p_invoice_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the goods with a customer', null, null);
  return coalesce((select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number, 'line_id', o.line_id,
             'name', coalesce(s.name, o.line ->> 'description', ''), 'quantity', trim_scale(o.quantity)::text,
             'unit', coalesce(o.line #>> '{commercial,unit,label}', ''), 'on_delivery', g.on_delivery, 'since', g.since,
             'movements', g.movements) order by i.issued_at, i.id, o.line_id)
      from public.invoices i
     cross join lateral public.invoice_goods_out_lines(p_workspace_id, i.id) o
      left join public.services s on s.workspace_id = p_workspace_id and s.id = (o.line #>> '{stock,item_id}')::uuid
     cross join lateral (
       select bool_or(exists (select 1 from public.goods_delivery_movements gm where gm.workspace_id = p_workspace_id and gm.movement_id = x.movement_id)) as on_delivery,
              min(m.occurred_at) as since,
              jsonb_agg(jsonb_build_object('movement_id', x.movement_id, 'quantity', trim_scale(x.still_out)::text) order by x.movement_id)
                filter (where x.still_out > 0) as movements
         from public.invoice_goods_out(p_workspace_id, i.id) x
         join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = x.movement_id
        where x.invoice_line_id::text = o.line_id) g
     where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null
       and (i.id = p_invoice_id or p_invoice_id is null and i.member_id = p_member_id and i.voided_at is not null)), '[]');
end;
$function$
