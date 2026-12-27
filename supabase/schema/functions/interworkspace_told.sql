-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_told(p_workspace_id uuid, p_id uuid, p_change_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('id', o.id, 'change_id', c.id, 'side', c.side, 'number', c.number, 'kind', c.kind, 'state', c.state,
      'refusal', nullif(c.refusal, ''), 'sync_state', o.sync_state, 'sync_reason', nullif(o.sync_reason, ''),
      'sync_detail', case when p_workspace_id = o.buyer_workspace_id and o.sync_detail <> '{}' then o.sync_detail end,
      'document_id', case p_workspace_id when o.workspace_id then o.sales_order_id else o.purchase_order_id end))
    from public.interworkspace_orders o left join public.interworkspace_changes c on c.id = p_change_id and c.order_id = o.id where o.id = p_id;
$function$
