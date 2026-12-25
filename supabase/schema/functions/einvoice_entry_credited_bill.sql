-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_credited_bill(p_entry einvoice_inbox)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with bills as (
    select d.id, d.supplier_id, d.original_reference from public.purchase_documents d
     where d.workspace_id = p_entry.workspace_id and d.kind = 'bill' and d.state not in ('rejected', 'cancelled'))
  select coalesce(
    (select b.id from public.einvoice_inbox i
       join public.purchase_sources s on s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id
       join bills b on b.id = s.purchase_id
      where i.workspace_id = p_entry.workspace_id and i.source_invoice_id = p_entry.credited_invoice_id),
    (select case when count(*) = 1 then (array_agg(b.id))[1] end from bills b
      where b.supplier_id = p_entry.supplier_id
        and upper(regexp_replace(b.original_reference, '\s', '', 'g')) = upper(regexp_replace(p_entry.credited_number, '\s', '', 'g'))));
$function$
