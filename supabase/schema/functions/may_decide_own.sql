-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.may_decide_own(p_workspace_id uuid, p_permission text, p_member_id uuid, p_gross_minor bigint DEFAULT NULL::bigint, p_currency text DEFAULT NULL::text, p_also text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m
                     where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'active')
     or not public.member_has_permission(p_member_id, p_permission)
     or (p_also is not null and not public.member_has_permission(p_member_id, p_also)) then
    return null;
  end if;
  if not exists (select 1 from public.decision_holders(p_workspace_id, p_permission, p_member_id, p_also)) then
    return 'sole';
  end if;
  -- an amount said to be in another currency was not converted, so it is not compared
  if (p_currency is null or p_currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id))
     and p_gross_minor < public.workspace_limit_minor(p_workspace_id, 'purchase.single_approval_below_units') then
    return 'limit';
  end if;
  -- somebody else would decide it live; where one only ever practised, the owner takes that second decision too
  if public.practises_alone(p_workspace_id)
     and exists (select 1 from public.members m where m.id = p_member_id and m.is_owner) then
    return 'test_side';
  end if;
  return null;
end;
$function$
