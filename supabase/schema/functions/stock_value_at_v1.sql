-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_value_at_v1(p_workspace_id uuid, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to see the stock' using errcode = 'DKN01';
  end if;
  perform public.stock_reader(p_workspace_id);
  if not public.stock_sees_cost(p_workspace_id) then
    raise exception 'not allowed to see what goods cost' using errcode = 'DKN01';
  end if;
  with q as (
    select m.item_id, m.lot_id,
           sum(case when not kt.virtual then m.quantity else 0 end)
         - sum(case when not kf.virtual then m.quantity else 0 end) as quantity
      from public.stock_movements m
      join public.stock_locations lf on lf.id = m.from_location_id
      join public.stock_location_kinds kf on kf.key = lf.kind
      join public.stock_locations lt on lt.id = m.to_location_id
      join public.stock_location_kinds kt on kt.key = lt.kind
     where m.workspace_id = p_workspace_id and m.occurred_at <= coalesce(p_at, public.business_now(p_workspace_id))
     group by m.item_id, m.lot_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item_id', q.item_id, 'lot_id', q.lot_id, 'quantity', q.quantity,
           'unit_cost', case when l.cost_state = 'known' then l.total_cost_minor::numeric / l.quantity_received end,
           'cost_state', l.cost_state,
           'value_minor', case when l.cost_state = 'known' then round(q.quantity * l.total_cost_minor / l.quantity_received) end)
           order by q.item_id, q.lot_id), '[]'::jsonb)
    into v_rows
    from q left join lateral (
      -- without the VAT that counts only from later
      select s.cost_state, s.quantity_received, s.total_cost_minor - public.stock_lot_vat_after(s.id, coalesce(p_at, public.business_now(p_workspace_id))) as total_cost_minor
        from public.stock_lots s where s.id = q.lot_id) l on true
   where q.quantity <> 0;
  return jsonb_build_object(
    'at', coalesce(p_at, public.business_now(p_workspace_id)),
    'items', v_rows,
    'rows_without_cost', (select count(*) from jsonb_array_elements(v_rows) r where r ->> 'value_minor' is null),
    'total_minor', coalesce((select sum((r ->> 'value_minor')::numeric)
                               from jsonb_array_elements(v_rows) r
                              where r ->> 'value_minor' is not null), 0));
end;
$function$
