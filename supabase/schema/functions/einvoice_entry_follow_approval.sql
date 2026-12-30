-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_follow_approval()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_entry public.einvoice_inbox;
begin
  for v_entry in
    -- a decision on the entry taken at this moment is waited for
    select i.* from public.einvoice_inbox i
     where i.workspace_id = new.workspace_id and i.source_invoice_id is not null
       and i.id in (select s.source_id from public.purchase_sources s where s.purchase_id = new.id and s.source_kind = 'inbox')
     order by i.id for update
  loop
    if v_entry.status = 'rejected' or v_entry.matched_event_id is not null and not exists (
         select 1 from public.purchase_sources e
          where e.purchase_id = new.id and e.source_kind = 'expense_event' and e.source_id = v_entry.matched_event_id) then
      perform public.refuse('DKD01', jsonb_build_object('state', v_entry.status, 'inbox_id', v_entry.id),
                            'the invoice of this purchase was already decided');
    end if;
    update public.einvoice_inbox set status = 'matched', decided_by = new.decided_by_member_id, decided_at = public.business_now(new.workspace_id)
     where id = v_entry.id and status = 'received'
       and not exists (select 1 from public.purchase_sources s
                        where s.purchase_id = new.id and s.source_kind = 'inbox' and s.source_id = v_entry.id and s.linked_after_draft);
  end loop;
  return null;
end;
$function$
