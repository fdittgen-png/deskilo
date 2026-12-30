-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_link_deliveries_v1(p_workspace_id uuid)
 RETURNS TABLE(invoice_id uuid, delivered_at timestamp with time zone, business_id uuid, business text, state text, refused_on date, refused_reason text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'deliveries are read by whoever issues invoices' using errcode = 'DKN01';
  end if;
  return query
  select distinct on (d.invoice_id) d.invoice_id, d.delivered_at, d.target_workspace_id, coalesce(w.name, i.member_name),
         case when d.refused_on is not null then 'refused'
              when exists (select 1 from public.einvoice_inbox e
                            where e.workspace_id = d.target_workspace_id and e.source_invoice_id = d.invoice_id
                              and e.status = 'received' and e.opened_at is null
                              and public.einvoice_entry_told_since(e) <= case when public.workspace_was_dated(d.workspace_id) or public.workspace_was_dated(d.target_workspace_id)
                                then d.created_datetime -- real time: only the evidence puts what two businesses did in one order
                                else d.delivered_at end) then 'unopened'
              else 'handed_over' end, d.refused_on, d.refused_reason
    from public.invoice_link_deliveries d join public.invoices i on i.id = d.invoice_id
    left join public.workspaces w on w.id = d.target_workspace_id
   where d.workspace_id = p_workspace_id
   order by d.invoice_id, d.delivered_at, d.id;
end;
$function$
