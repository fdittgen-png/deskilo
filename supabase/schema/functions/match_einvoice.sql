-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_einvoice(p_inbox_id uuid, p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.einvoice_inbox;
  v_event public.events;
  v_member uuid;
begin
  select * into v_doc from public.einvoice_inbox where id = p_inbox_id for update;
  if v_doc.id is null
     or not public.has_permission(v_doc.workspace_id, 'approveExpenses') then
    raise exception 'unknown inbox document';
  end if;
  if v_doc.status <> 'received' or public.einvoice_entry_held(v_doc, p_event_id) then
    raise exception 'this invoice was already decided' using errcode = 'DKD01';
  end if;
  select * into v_event from public.events where id = p_event_id;
  if v_event.id is null or v_event.workspace_id <> v_doc.workspace_id
     or v_event.type <> 'expense' then
    raise exception 'that is not an expense of this space';
  end if;
  if v_event.status not in ('pending', 'confirmed') then
    raise exception 'that expense was not accepted';
  end if;
  if exists (select 1 from public.einvoice_inbox
              where matched_event_id = p_event_id) then
    raise exception 'that expense already has its invoice';
  end if;
  select id into v_member from public.members
   where workspace_id = v_doc.workspace_id and user_id = auth.uid() and status = 'active';
  update public.einvoice_inbox
     set status = 'matched', matched_event_id = p_event_id,
         decided_by = v_member, decided_at = public.business_now(v_doc.workspace_id)
   where id = p_inbox_id;
end;
$function$
