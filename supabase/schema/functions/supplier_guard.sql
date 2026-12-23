-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_guard(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
begin
  if auth.uid() is null or not (public.has_permission(p_workspace_id, 'manageBilling')
                                         or public.has_permission(p_workspace_id, 'managePurchases')) then
    raise exception 'not allowed to manage suppliers' using errcode = 'DKN01';
  end if;
  -- whoever orders needs the suppliers as whoever records an expense does
  if not (public.feature_effective(p_workspace_id, 'supplyExpenses') or public.feature_effective(p_workspace_id, 'purchases')) then
    raise exception 'supplier management is switched off in this space' using errcode = 'DKN01';
  end if;
  select id into v_member from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  return v_member;
end;
$function$
