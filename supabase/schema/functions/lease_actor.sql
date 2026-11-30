-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_actor(p_workspace_id uuid, p_write boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.feature_effective(p_workspace_id, 'premisesLease') then
    raise exception 'the premises lease is switched off in this space';
  end if;
  if p_write then
    if not public.has_permission(p_workspace_id, 'manageLease') then
      raise exception 'you may not manage the lease';
    end if;
    if not public.feature_effective(p_workspace_id, 'supplyExpenses') then
      raise exception 'suppliers are switched off in this space';
    end if;
  elsif not (public.has_permission(p_workspace_id, 'viewFinances')
             or public.has_permission(p_workspace_id, 'manageLease')) then
    raise exception 'you may not read the lease';
  end if;
  return v_me;
end;
$function$
