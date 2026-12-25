-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_link_deliveries_v1(p_workspace_id uuid)
 RETURNS TABLE(invoice_id uuid, delivered_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select d.invoice_id, max(d.delivered_at) from public.invoice_link_deliveries d
   where d.workspace_id = p_workspace_id group by d.invoice_id;
end;
$function$
