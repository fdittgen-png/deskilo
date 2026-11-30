-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_settlement(p_workspace_id uuid, p_obligation_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('state', 'listed',
           'items', coalesce(jsonb_agg(x.j order by x.ord, x.id) filter (where x.rn <= 50), '[]'::jsonb),
           'truncated', coalesce(max(x.rn) > 50, false))
    from (
      select a.id, a.created_datetime as ord,
             row_number() over (order by a.created_datetime, a.id) as rn,
             jsonb_build_object(
               'allocation_id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents,
               'original_allocation_id', a.original_allocation_id,
               'payment_id', a.payment_id, 'payment_state', p.state, 'method', p.method,
               'reported_paid_on', p.reported_paid_on, 'currency', p.currency) as j
        from public.purchase_settlement_allocations a
        join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.obligation_id = p_obligation_id) x;
$function$
