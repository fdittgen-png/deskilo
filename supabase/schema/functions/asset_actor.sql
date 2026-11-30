-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.asset_actor(p_workspace_id uuid, p_review boolean)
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
  if not public.feature_effective(p_workspace_id, 'assetRegister') then
    raise exception 'the equipment register is switched off in this space';
  end if;
  if p_review then
    if not (public.has_permission(p_workspace_id, 'manageBilling')
            and public.has_permission(p_workspace_id, 'viewFinances')) then
      raise exception 'you may not decide the accounting treatment of equipment';
    end if;
  elsif not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'you may not register equipment';
  end if;
  return v_me;
end;
$function$
