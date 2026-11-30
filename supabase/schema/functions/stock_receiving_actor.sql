-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_receiving_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to receive into stock' using errcode = 'DKN01';
  end if;
  select id into v_me from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_me is null or not (public.has_permission(p_workspace_id, 'managePurchases')
                          and public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to receive into stock' using errcode = 'DKN01';
  end if;
  if not (public.feature_effective(p_workspace_id, 'purchases')
          and public.feature_effective(p_workspace_id, 'purchaseOrders')
          and public.feature_effective(p_workspace_id, 'stockManagement')
          and public.feature_effective(p_workspace_id, 'stockReceiving')) then
    raise exception 'receiving into stock is off in this business' using errcode = 'DKG01';
  end if;
  return v_me;
end;
$function$
