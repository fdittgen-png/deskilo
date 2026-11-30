-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_match_candidates(p_inbox_id uuid)
 RETURNS TABLE(event_id uuid, filed_on date, category text, note text, amount_cents bigint, status text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_doc public.einvoice_inbox;
begin
  select * into v_doc from public.einvoice_inbox where id = p_inbox_id;
  if v_doc.id is null
     or not public.has_permission(v_doc.workspace_id, 'approveExpenses') then
    raise exception 'unknown inbox document';
  end if;
  return query
    select e.id, e.created_at::date, coalesce(e.payload ->> 'category', ''),
           coalesce(e.payload ->> 'note', ''),
           (e.payload ->> 'amount_cents')::bigint, e.status
      from public.events e
     where e.workspace_id = v_doc.workspace_id
       and e.type = 'expense'
       and e.status in ('pending', 'confirmed')
       and (e.payload ->> 'amount_cents')::bigint = v_doc.gross_cents
       and not exists (select 1 from public.einvoice_inbox i
                        where i.matched_event_id = e.id)
     order by e.created_at desc
     limit 50;
end;
$function$
