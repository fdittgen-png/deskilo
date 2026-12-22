-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_issuer(p_workspace_id uuid, p_customer_id uuid)
 RETURNS members
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.* from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active'
     and (m.is_owner or m.id = public.session_caller_member(p_workspace_id)
          or exists (select 1 from public.session_practitioner_billing_customers b
                      where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.linked_by_member_id = m.id))
   order by m.id = public.session_caller_member(p_workspace_id) desc nulls last, m.is_owner, m.joined_at, m.id
   limit 1
$function$
