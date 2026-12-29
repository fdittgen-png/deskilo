-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_goods_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the goods of a credit note', null, null);
  return coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id', g.line_id, 'name', g.name, 'quantity', trim_scale(g.quantity)::text,
             'unit', g.unit, 'place', coalesce(g.place, ''), 'may_go_again', g.may_go_again,
             'closed_order', case when g.may_go_again then g.closed_order end)))
      from public.credit_note_goods_lines(p_workspace_id, p_invoice_id) g
     where exists (select 1 from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.voided_at is null)), '[]'::jsonb);
end;
$function$
