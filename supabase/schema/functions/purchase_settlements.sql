-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_settlements(p_workspace_id uuid, p_purchase_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(purchase_id uuid, allocation_id uuid, day date, amount_cents bigint, recorded timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), live as (
    select a.id, a.amount_cents, coalesce(a.happened_at, a.created_datetime) as happened, o.purchase_id as settles, a.credit_document_id, a.supplier_credit_id,
           coalesce(p.reported_paid_on, (coalesce(a.happened_at, a.created_datetime) at time zone ws.tz)::date) as day
      from ws
      join public.purchase_settlement_allocations a on a.workspace_id = p_workspace_id and a.amount_cents > 0
      join public.purchase_obligations o on o.id = a.obligation_id
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where (p_purchase_id is null or o.purchase_id = p_purchase_id or a.credit_document_id = p_purchase_id)
       and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
  )
  select x.doc, x.id, x.day, x.amount_cents, x.happened
    from (select live.settles as doc, live.* from live
          union all
          -- the later use of what a supplier owes settles the later bill; the note itself was settled when it was applied
          select live.credit_document_id, live.* from live where live.credit_document_id is not null and live.supplier_credit_id is null
          union all
          select c.credit_document_id, c.id, c.amount_cents, coalesce(c.happened_at, c.created_datetime), null, null, null, (coalesce(c.happened_at, c.created_datetime) at time zone ws.tz)::date
            from ws join public.purchase_supplier_credits c on c.workspace_id = p_workspace_id
              join public.purchase_documents n on n.id = c.credit_document_id and n.state = 'approved') x
   where p_purchase_id is null or x.doc = p_purchase_id;
$function$
