-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_link_deliveries_v1(p_workspace_id uuid)
 RETURNS TABLE(invoice_id uuid, delivered_at timestamp with time zone, business_id uuid, business text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select distinct on (d.invoice_id) d.invoice_id, d.delivered_at, d.target_workspace_id, coalesce(w.name, i.member_name)
    from public.invoice_link_deliveries d join public.invoices i on i.id = d.invoice_id
    left join public.workspaces w on w.id = d.target_workspace_id
   where d.workspace_id = p_workspace_id
   order by d.invoice_id, d.delivered_at, d.id;
end;
$function$
