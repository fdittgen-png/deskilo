-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_goods_trace_v1(p_workspace_id uuid, p_movement_id uuid DEFAULT NULL::uuid, p_lot_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ids uuid[];
  v_truncated boolean := false;
begin
  perform public.stock_trace_reader(p_workspace_id);
  if (p_movement_id is null) = (p_lot_id is null) then
    raise exception 'name a movement or a lot' using errcode = 'DKG09';
  end if;
  if p_movement_id is not null then
    v_ids := array[p_movement_id];
  else
    if not exists (select 1 from public.stock_lots where id = p_lot_id and workspace_id = p_workspace_id) then
      raise exception 'unknown lot' using errcode = 'DKG07';
    end if;
    -- a lot not put away through a receipt names the movements that carry it
    select array_agg(id) into v_ids from (
      select x.id from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.lot_id = p_lot_id
         and (x.receipt_line_id is not null
              or exists (select 1 from public.stock_receipt_allocations a where a.movement_id = x.id)
              or x.reason in ('receipt', 'opening'))
       order by x.occurred_at, x.id limit 21) q;
    -- one more than the bound says more follow
    if coalesce(array_length(v_ids, 1), 0) > 20 then
      v_truncated := true;
      v_ids := v_ids[1:20];
    end if;
  end if;
  return jsonb_build_object(
    'traces', coalesce((select jsonb_agg(public.stock_trace_one(p_workspace_id, id) order by ord)
                          from unnest(v_ids) with ordinality t(id, ord)), '[]'::jsonb),
    'truncated', v_truncated,
    'coverage', 'recorded relations only: nothing is matched on a name, a date or an amount');
end;
$function$
