-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reject_einvoice(p_inbox_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.einvoice_inbox;
  v_member uuid;
  v_reason text := trim(coalesce(p_reason, ''));
begin
  select * into v_doc from public.einvoice_inbox where id = p_inbox_id for update;
  if v_doc.id is null
     or not public.has_permission(v_doc.workspace_id, 'approveExpenses') then
    raise exception 'unknown inbox document';
  end if;
  if v_doc.status <> 'received' or public.einvoice_entry_held(v_doc, null) then
    raise exception 'this invoice was already decided' using errcode = 'DKD01';
  end if;
  if char_length(v_reason) not between 1 and 500 then
    raise exception 'a rejection needs a reason of 1-500 characters';
  end if;
  select id into v_member from public.members
   where workspace_id = v_doc.workspace_id and user_id = auth.uid() and status = 'active';
  update public.einvoice_inbox
     set status = 'rejected', reject_reason = v_reason,
         decided_by = v_member, decided_at = public.business_now(v_doc.workspace_id)
   where id = p_inbox_id;
end;
$function$
