-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_held(p_entry einvoice_inbox, p_event_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_entry.source_invoice_id is not null and exists (
    select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
     where s.workspace_id = p_entry.workspace_id and s.source_kind = 'inbox' and s.source_id = p_entry.id
       and (d.state in ('draft', 'pending') or d.state = 'approved' and p_event_id is not null)
       and not exists (select 1 from public.purchase_sources e
                        where e.purchase_id = d.id and e.source_kind = 'expense_event' and e.source_id = p_event_id));
$function$
