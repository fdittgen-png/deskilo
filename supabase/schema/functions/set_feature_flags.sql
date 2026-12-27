-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_feature_flags(p_workspace_id uuid, p_flags jsonb, p_expected jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only an owner changes the features' using errcode = 'DKN01';
  end if;
  perform public.interworkspace_hold_orders(array(select o.id from public.interworkspace_orders o where o.state = 'linked' and p_workspace_id in (o.workspace_id, o.buyer_workspace_id)));
  return public.feature_flags_write(p_workspace_id, p_flags, p_expected, '{"source": "by_hand"}'::jsonb);
end $function$
