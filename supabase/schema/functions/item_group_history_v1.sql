-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_history_v1(p_workspace_id uuid, p_group_id uuid DEFAULT NULL::uuid, p_item_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_finance boolean;
begin
  perform public.item_group_actor(p_workspace_id);
  v_finance := public.has_permission(p_workspace_id, 'viewFinances');
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', h.created_datetime, 'group_id', h.group_id, 'item_id', h.item_id,
             'parameter', h.parameter,
             'old', case when public.item_group_param_finance(h.parameter) and not v_finance then null else h.old_value end,
             'new', case when public.item_group_param_finance(h.parameter) and not v_finance then null else h.new_value end,
             'affected', h.affected,
             'kept_own', h.kept_own, 'skipped', h.skipped, 'by', h.changed_by_member_id) order by h.created_datetime desc, h.id)
      from (select * from public.item_group_history x
             where x.workspace_id = p_workspace_id
               and (p_group_id is null or x.group_id = p_group_id) and (p_item_id is null or x.item_id = p_item_id)
             order by x.created_datetime desc, x.id limit least(greatest(coalesce(p_limit, 50), 1), 200)) h), '[]'::jsonb);
end;
$function$
