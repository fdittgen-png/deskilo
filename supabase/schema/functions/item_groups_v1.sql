-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_groups_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_assistant boolean := public.mcp_is_delegated();
begin
  if auth.uid() is null
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the item groups' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockItemGroups') then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(case when v_assistant
        then jsonb_build_object('id', g.id, 'parent_id', g.parent_id, 'name', g.name)
        else (to_jsonb(g) - public.system_column_names() - 'workspace_id'
              - case when public.has_permission(p_workspace_id, 'viewFinances') then array[]::text[] else array['target_margin_bps', 'price_rounding'] end)
             || jsonb_build_object('items', (select count(*) from public.services s where s.group_id = g.id)) end
      order by coalesce((select p.name from public.item_groups p where p.id = g.parent_id), g.name), g.parent_id nulls first, g.name)
      from public.item_groups g where g.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
