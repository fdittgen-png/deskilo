-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.effective_payment_terms(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_out jsonb;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member_id;
  -- One sentence for "no such member" and for "not your workspace": a
  -- different answer for each would let a caller learn which ids exist.
  if v_ws is null or auth.uid() is null or not public.is_member_of(v_ws) then
    raise exception 'payment conditions belong to the workspace that agreed them';
  end if;
  select public.payment_terms_clean(w.invoice_legal)
         || coalesce(m.payment_terms, '{}'::jsonb)
         || jsonb_build_object('source',
              case when m.payment_terms is not null then 'member' else 'workspace' end)
    into v_out
    from public.members m join public.workspaces w on w.id = m.workspace_id
   where m.id = p_member_id;
  return v_out;
end $function$
