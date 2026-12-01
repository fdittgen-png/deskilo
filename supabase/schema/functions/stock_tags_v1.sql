-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_tags_v1(p_workspace_id uuid, p_owner jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item uuid;
  v_loc uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the tags' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockTags') then
    return '[]'::jsonb;
  end if;
  begin
    v_item := nullif(p_owner ->> 'item_id', '')::uuid;
    v_loc := nullif(p_owner ->> 'location_id', '')::uuid;
  exception when others then
    return '[]'::jsonb;
  end;
  return coalesce((
    select jsonb_agg(jsonb_build_object('tag_id', t.id, 'code', t.code, 'tag_kind', t.tag_kind, 'owner_kind', t.owner_kind,
             'variant_id', t.variant_id, 'lot_id', t.lot_id, 'unit', t.unit_code, 'piece_id', t.piece_id, 'bound_at', t.created_datetime)
           order by t.created_datetime, t.id)
      from public.stock_tags t
     where t.workspace_id = p_workspace_id and t.state = 'active'
       and ((v_item is not null and t.item_id = v_item) or (v_loc is not null and t.location_id = v_loc))), '[]'::jsonb);
end;
$function$
