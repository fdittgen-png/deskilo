-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_inbox_match_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.purchase_sources
    (workspace_id, purchase_id, source_kind, source_id, role, original_hash, original_reference)
  select new.workspace_id, s.purchase_id, 'inbox', new.id, 'evidence',
         coalesce(new.document_hash, ''), left(new.invoice_number, 200)
    from public.purchase_sources s
   where s.workspace_id = new.workspace_id
     and s.source_kind = 'expense_event' and s.source_id = new.matched_event_id
  on conflict (workspace_id, source_kind, source_id) do nothing;
  return null;
end;
$function$
