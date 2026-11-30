-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reorder_levels(p_workspace_id uuid, p_level_ids uuid[], p_expected uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current uuid[];
  v_count int;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if public.mcp_is_delegated() then raise exception 'levels are arranged in the Deskilo app'; end if;
  if p_workspace_id is null or not (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'manageSites')) then
    raise exception 'only the owner arranges the levels';
  end if;

  -- Lock every level of the workspace in a deterministic order first.
  perform 1 from public.levels where workspace_id = p_workspace_id order by id for update;

  select coalesce(array_agg(id order by sort_order, id), '{}') into v_current
    from public.levels where workspace_id = p_workspace_id;

  if p_expected is distinct from v_current then
    return jsonb_build_object('status', 'conflict', 'current', to_jsonb(v_current));
  end if;

  select count(distinct x) into v_count from unnest(coalesce(p_level_ids, '{}')) x;
  if v_count <> coalesce(cardinality(p_level_ids), 0)
     or v_count <> cardinality(v_current)
     or exists (select 1 from unnest(p_level_ids) x where x <> all (v_current)) then
    return jsonb_build_object('status', 'refused', 'reason', 'not_a_permutation');
  end if;

  update public.levels l
     set sort_order = o.ord - 1
    from unnest(p_level_ids) with ordinality as o(id, ord)
   where l.id = o.id and l.workspace_id = p_workspace_id;

  return jsonb_build_object('status', 'saved', 'order', to_jsonb(p_level_ids));
end;
$function$
