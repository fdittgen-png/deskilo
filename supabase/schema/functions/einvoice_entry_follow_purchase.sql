-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_follow_purchase()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.einvoice_inbox i set status = 'matched', decided_by = d.decided_by_member_id, decided_at = now()
    from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id and d.state = 'approved'
   where d.id = case when tg_table_name = 'purchase_documents' then new.id else (to_jsonb(new) ->> 'purchase_id')::uuid end
     and s.source_kind = 'inbox' and i.workspace_id = s.workspace_id and i.id = s.source_id
     and i.source_invoice_id is not null and i.status = 'received';
  return null;
end;
$function$
