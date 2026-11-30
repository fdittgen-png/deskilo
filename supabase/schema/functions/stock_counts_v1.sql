-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_counts_v1(p_workspace_id uuid, p_state text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_member_of(p_workspace_id)
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')
             or public.has_permission(p_workspace_id, 'approveStockAdjustments')) then
    raise exception 'not allowed to read the counts' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockCounts') then
    raise exception 'counts are off in this business' using errcode = 'DKG01';
  end if;
  if p_state is not null and p_state not in ('recorded', 'applied', 'rejected', 'cancelled') then
    raise exception 'a state is recorded, applied, rejected or cancelled' using errcode = 'DKG07';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'count_id', c.count_id, 'item_id', c.item_id, 'variant_id', c.variant_id, 'lot_id', c.lot_id,
      'location_id', c.location_id, 'observed', c.observed_quantity::text, 'baseline', c.baseline_quantity::text,
      'difference', (c.observed_quantity - c.baseline_quantity)::text, 'state', c.state, 'reason', c.reason,
      'author_member_id', c.author_member_id, 'decided_by_member_id', c.decided_by_member_id,
      'decided_at', c.decided_at, 'movement_id', c.applied_movement_id,
      'stale', c.state = 'recorded'
               and public.stock_scope_moves(c.workspace_id, c.item_id, c.variant_id, c.lot_id, c.location_id) <> c.baseline_moves)
      order by c.created_datetime, c.id)
      from public.stock_counts c
     where c.workspace_id = p_workspace_id and (p_state is null or c.state = p_state)
  ), '[]'::jsonb);
end;
$function$
