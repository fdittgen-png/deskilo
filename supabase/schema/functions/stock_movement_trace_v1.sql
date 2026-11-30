-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_movement_trace_v1(p_workspace_id uuid, p_movement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m public.stock_movements;
  v_move_hide text[] := case when public.stock_sees_cost(p_workspace_id) then array[]::text[]
                             else array['unit_cost', 'receipt_line_id', 'purchase_line_id'] end;
  v_lot_hide text[] := case when public.stock_sees_cost(p_workspace_id) then array[]::text[]
                            else array['total_cost_minor', 'receipt_line_id', 'source_currency', 'source_rate'] end;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to see the stock' using errcode = 'DKN01';
  end if;
  perform public.stock_reader(p_workspace_id);
  select * into m from public.stock_movements where id = p_movement_id and workspace_id = p_workspace_id;
  if m.id is null then
    raise exception 'unknown movement' using errcode = 'DKG07';
  end if;
  return jsonb_build_object(
    'movement', to_jsonb(m) - public.system_column_names() - v_move_hide,
    'lot', (select (to_jsonb(l) || case when l.cost_state = 'unknown' then jsonb_build_object('total_cost_minor', null) else '{}'::jsonb end)
                - public.system_column_names() - v_lot_hide from public.stock_lots l where l.id = m.lot_id),
    'lot_movements', case when m.lot_id is null then '[]'::jsonb else coalesce((
      select jsonb_agg(to_jsonb(x) - public.system_column_names() - v_move_hide order by x.occurred_at, x.line_no, x.part)
        from public.stock_movements x where x.lot_id = m.lot_id), '[]'::jsonb) end);
end;
$function$
