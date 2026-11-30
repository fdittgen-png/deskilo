-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_effective_settings_v1(p_workspace_id uuid, p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_out jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to read the stock settings' using errcode = 'DKN01';
  end if;
  if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the stock settings' using errcode = 'DKN01';
  end if;
  select workspace_id into v_ws from public.services where id = p_item_id;
  if v_ws is distinct from p_workspace_id then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  v_out := public.item_effective_core(p_item_id);
  -- the margin and the rounding show what goods cost: they are read with the finances
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    v_out := jsonb_set(jsonb_set(v_out, '{parameters,target_margin_bps}', jsonb_build_object('value', null, 'source', 'hidden')),
                       '{parameters,price_rounding}', jsonb_build_object('value', null, 'source', 'hidden'));
  end if;
  return v_out;
end;
$function$
