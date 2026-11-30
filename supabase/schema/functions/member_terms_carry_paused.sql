-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_terms_carry_paused(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_n integer;
begin
  insert into public.member_term_changes (workspace_id, member_id, kind, to_status, from_status,
    due_on, applied_on, state, source, reason)
  select m.workspace_id, m.id, 'status', 'paused', 'active',
         date_trunc('month', public.workspace_today(m.workspace_id))::date,
         public.workspace_today(m.workspace_id), 'applied', 'carried',
         'paused before dated terms began'
    from public.members m
   where m.status = 'paused'
     and (p_workspace_id is null or m.workspace_id = p_workspace_id)
     and not exists (select 1 from public.member_term_changes c
                      where c.member_id = m.id and c.kind = 'status');
  get diagnostics v_n = row_count;
  return v_n;
end;
$function$
