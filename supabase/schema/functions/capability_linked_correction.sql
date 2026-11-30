-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.capability_linked_correction(p_connection_id uuid, p_document_kind text, p_document_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.accounting_connections c
      join public.capability_states s
        on s.workspace_id = c.workspace_id and s.capability_key = 'accountingConnectors' and s.state = 'servicing'
      join public.invoices i
        on i.id = p_document_id and i.workspace_id = c.workspace_id
      join public.invoices o
        on o.id = i.replaces_invoice_id and o.workspace_id = c.workspace_id
      join public.accounting_deliveries d
        on d.connection_id = c.id and d.workspace_id = c.workspace_id
       and d.document_id = o.id and d.status = 'acknowledged'
     where c.id = p_connection_id
       and c.revoked_at is null and c.status = 'connected'
       and btrim(p_document_kind) in ('invoice', 'credit_note')
       and public.feature_effective(c.workspace_id, 'accountingConnectors'));
$function$
