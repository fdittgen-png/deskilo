-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_used(p_workspace_id uuid, p_sale uuid, p_to timestamp with time zone)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(a.amount_minor), 0)::bigint
    from (select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_sale_allocations x
           where x.workspace_id = p_workspace_id and x.entitlement_id = p_sale
          union all
          select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_sale_allocations x
           where x.workspace_id = p_workspace_id and x.invoice_id = p_sale and x.entitlement_id is null
          union all
          select x.session_id, x.kind, x.written_at, x.amount_minor from public.session_entitlements e
            join public.session_sale_allocations x on x.workspace_id = e.workspace_id and x.entitlement_id = e.id
           where e.workspace_id = p_workspace_id and e.source_kind = 'counter' and e.source_line_id = p_sale) a
    join public.sessions s on s.workspace_id = p_workspace_id and s.id = a.session_id
   where s.ends_at <= public.business_now(p_workspace_id) and case when a.kind = 'use' then s.starts_at else greatest(s.starts_at, a.written_at) end < p_to
$function$
