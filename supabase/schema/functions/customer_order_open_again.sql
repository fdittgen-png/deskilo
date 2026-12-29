-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_open_again(p_workspace_id uuid, p_actor uuid, p_order_id uuid, p_credit_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  -- the event is about the person who did it: a member who is the customer reads nothing of it
  perform public.record_applied_event(p_workspace_id, 'invoice_void', p_actor, p_actor, jsonb_build_object(
      'invoice_id', i.id, 'number', i.number, 'amount_cents', abs(i.total_cents),
      'order_opened_again', jsonb_build_object('order_id', o.id, 'number', o.reference, 'at', o.closed_at,
        'by', o.closed_by_member_id, 'revision', o.closed_revision, 'reason', o.close_reason)))
     from public.customer_orders o join public.invoices i on i.id = p_credit_id and i.workspace_id = o.workspace_id
    where o.id = p_order_id and o.workspace_id = p_workspace_id and o.closed_at is not null;
  update public.customer_orders o
     set closed_at = null, close_reason = '', closed_by_member_id = null, closed_revision = null, close_request_id = null,
         closed_ordered = null, closed_delivered = null
   where o.id = p_order_id and o.workspace_id = p_workspace_id and o.closed_at is not null;
end;
$function$
