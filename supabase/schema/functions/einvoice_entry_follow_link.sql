-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_follow_link()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state text;
begin
  select d.state into v_state from public.purchase_documents d where d.id = new.purchase_id;
  new.linked_after_draft := v_state <> 'draft';
  if v_state = 'approved' and public.has_permission(new.workspace_id, 'approveExpenses')
     and not exists (select 1 from public.purchase_sources s where s.workspace_id = new.workspace_id and s.source_kind = 'inbox'
                        and s.source_id = new.source_id and s.purchase_id <> new.purchase_id) then
    update public.einvoice_inbox i set status = 'matched', decided_at = public.business_now(new.workspace_id),
           decided_by = (select m.id from public.members m where m.workspace_id = new.workspace_id and m.user_id = auth.uid() and m.status = 'active')
     where i.id = new.source_id and i.workspace_id = new.workspace_id and i.source_invoice_id is not null and i.status = 'received';
  end if;
  return new;
end;
$function$
