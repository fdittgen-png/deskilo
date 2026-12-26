-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_since(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_source_kind
           when 'quote' then (select d.decided_on from public.customer_quote_decisions d
                               where d.workspace_id = w.id and d.quote_id = p_source_id)
           else (case p_source_kind
                   when 'order' then (select min(r.confirmed_at) from public.customer_order_revisions r
                                       where r.workspace_id = w.id and r.order_id = p_source_id)
                   when 'invoice' then (select i.issued_at from public.invoices i
                                         where i.workspace_id = w.id and i.id = p_source_id)
                 end at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date end
    from public.workspaces w where w.id = p_workspace_id
$function$
