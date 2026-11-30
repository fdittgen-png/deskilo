-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_approval_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or public.feature_effective(p_workspace_id, 'purchases') is not true
     or not coalesce(public.has_permission(p_workspace_id, 'approveExpenses'), false) then
    raise exception using errcode = '42501', message = 'purchase approvals are not available';
  end if;
  select id into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member is null then
    raise exception using errcode = '42501', message = 'purchase approvals are not available';
  end if;
  return v_member;
end;
$function$
