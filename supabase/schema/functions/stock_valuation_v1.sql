-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_valuation_v1(p_workspace_id uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at timestamptz := coalesce(p_at, public.business_now(p_workspace_id));
  v_currency text;
  v_lines jsonb; v_uncosted jsonb;
  v_lines_n int; v_uncosted_n int;
  v_known numeric; v_counted int; v_recorded timestamptz;
begin
  perform public.stock_trace_reader(p_workspace_id);
  if not public.stock_sees_cost(p_workspace_id) then
    raise exception 'not allowed to see what goods cost' using errcode = 'DKN01';
  end if;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  select count(*), max(m.created_datetime) into v_counted, v_recorded
    from public.stock_movements m where m.workspace_id = p_workspace_id and m.occurred_at <= v_at;
  with q as (
    select m.item_id, m.variant_id, m.lot_id,
           sum(case when not kt.virtual then m.quantity else 0 end)
         - sum(case when not kf.virtual then m.quantity else 0 end) as quantity
      from public.stock_movements m
      join public.stock_locations lf on lf.id = m.from_location_id
      join public.stock_location_kinds kf on kf.key = lf.kind
      join public.stock_locations lt on lt.id = m.to_location_id
      join public.stock_location_kinds kt on kt.key = lt.kind
     where m.workspace_id = p_workspace_id and m.occurred_at <= v_at
     group by m.item_id, m.variant_id, m.lot_id
  ), j as (
    select q.*, l.cost_state, l.total_cost_minor - public.stock_lot_vat_after(l.id, v_at) as total_cost_minor, l.quantity_received, l.source_currency, l.source_rate
      from q left join public.stock_lots l on l.id = q.lot_id and l.workspace_id = p_workspace_id
     where q.quantity <> 0
  )
  select
    coalesce((select sum(round(x.quantity * x.total_cost_minor / x.quantity_received))
                from j x where x.cost_state = 'known'), 0),
    coalesce((select jsonb_agg(jsonb_build_object(
                'item_id', x.item_id, 'variant_id', x.variant_id, 'lot_id', x.lot_id,
                'quantity', x.quantity::text, 'cost_state', 'known',
                'unit_cost_minor', (x.total_cost_minor::numeric / x.quantity_received)::text,
                'value_minor', round(x.quantity * x.total_cost_minor / x.quantity_received),
                'source_currency', x.source_currency, 'source_rate', x.source_rate::text)
                order by x.item_id, x.variant_id nulls first, x.lot_id)
                from (select * from j y where y.cost_state = 'known'
                       order by y.item_id, y.variant_id nulls first, y.lot_id limit 200) x), '[]'::jsonb),
    (select count(*) from j y where y.cost_state = 'known'),
    coalesce((select jsonb_agg(jsonb_build_object(
                'item_id', u.item_id, 'variant_id', u.variant_id, 'quantity', u.quantity::text,
                'reason', u.reason) order by u.item_id, u.variant_id nulls first, u.reason)
                from (select * from (
                        select x.item_id, x.variant_id, sum(x.quantity) as quantity,
                               case when x.lot_id is null then 'no_lot' else 'cost_unknown' end as reason
                          from j x
                         where x.lot_id is null or x.cost_state = 'unknown'
                         group by x.item_id, x.variant_id,
                                  case when x.lot_id is null then 'no_lot' else 'cost_unknown' end) g
                       order by g.item_id, g.variant_id nulls first, g.reason limit 200) u), '[]'::jsonb),
    (select count(*) from (select 1 from j x where x.lot_id is null or x.cost_state = 'unknown'
                            group by x.item_id, x.variant_id, x.lot_id is null) g)
    into v_known, v_lines, v_lines_n, v_uncosted, v_uncosted_n;
  return jsonb_build_object(
    'basis', 'operational: recorded movements at recorded lot costs; not a posted stock-book balance',
    'cutoff', v_at,
    'calculated_at', clock_timestamp(), -- real time: when it was worked out
    'currency', v_currency,
    'movements_counted', v_counted,
    'last_recorded_at', v_recorded,
    'known_total_minor', v_known,
    -- the lists are bounded (200 each, ordered by item): the total and `complete` count everything
    'lines', v_lines,
    'lines_truncated', v_lines_n > 200,
    'uncosted', v_uncosted,
    'uncosted_truncated', v_uncosted_n > 200,
    'complete', v_uncosted_n = 0,
    'coverage', 'movements dated up to the cutoff, as recorded when this was calculated; a later-recorded earlier-dated movement changes a later calculation');
end;
$function$
