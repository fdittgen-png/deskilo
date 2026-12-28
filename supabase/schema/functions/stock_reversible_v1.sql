-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_reversible_v1(p_workspace_id uuid, p_movement_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock'))
     or not public.is_member_of(p_workspace_id) then
    raise exception 'not allowed to read the stock' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockReturns') then
    raise exception 'returns are off in this business' using errcode = 'DKG01';
  end if;
  if cardinality(coalesce(p_movement_ids, array[]::uuid[])) > 200 then
    raise exception 'at most 200 movements at once' using errcode = 'DKG07';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'movement_id', m.id, 'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
      'reason', m.reason, 'quantity', m.quantity::text,
      'reversed', coalesce(r.total, 0)::text, 'remaining', (m.quantity - coalesce(r.total, 0))::text,
      'may_go_again', coalesce(g.most > 0, g.may), 'again_most', trim_scale(g.most)::text,
      'again_whole', public.goods_again_whole(p_workspace_id, m.id),
      'reversals', coalesce(r.list, '[]'::jsonb)) order by m.id)
      from public.stock_movements m
      left join lateral (
        select sum(x.quantity) as total,
               jsonb_agg(jsonb_build_object('return_id', x.return_id, 'return_line_id', x.return_line_id,
                 'kind', x.kind, 'quantity', x.quantity::text, 'movement_id', x.movement_id, 'again', x.goods_again) order by x.created_datetime, x.id) as list
          from public.stock_reversals x where x.workspace_id = m.workspace_id and x.source_movement_id = m.id) r on true
      left join lateral (select y.may, case when y.may then greatest(least(m.quantity - coalesce(r.total, 0), public.goods_again_room(p_workspace_id, m.id)), 0) end as most
        from (select m.quantity > coalesce(r.total, 0) and public.goods_may_go_again(p_workspace_id, m.id) as may) y) g on true
     where m.workspace_id = p_workspace_id and m.id = any (p_movement_ids)
  ), '[]'::jsonb);
end;
$function$
