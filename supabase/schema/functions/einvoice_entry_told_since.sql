-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_told_since(p_entry einvoice_inbox)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.tells_refusals_since
    from public.party_links l
   where l.id = p_entry.link_id and l.workspace_id = p_entry.workspace_id and l.state = 'confirmed'
     and exists (select 1 from public.invoice_link_deliveries d join public.billing_party_links b on b.id = d.link_id
                  where d.invoice_id = p_entry.source_invoice_id and d.target_workspace_id = p_entry.workspace_id
                    and d.workspace_id = l.target_workspace_id and b.state = 'confirmed')
     and not exists (select 1 from public.businesses_at_rest r where r.workspace_id = l.target_workspace_id);
$function$
