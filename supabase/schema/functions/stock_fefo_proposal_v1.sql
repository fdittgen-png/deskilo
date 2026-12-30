-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_fefo_proposal_v1(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_location_id uuid, p_quantity numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := (public.business_now(p_workspace_id) at time zone coalesce(
    (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date;
  v_left numeric := p_quantity;
  v_lots jsonb := '[]'::jsonb;
  r record;
  v_take numeric;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to see the stock' using errcode = 'DKN01';
  end if;
  perform public.stock_reader(p_workspace_id);
  if p_quantity is null or p_quantity <= 0 then
    raise exception 'a quantity above zero' using errcode = 'DKG07';
  end if;
  for r in
    select b.lot_id, l.lot_code, l.expires_on, b.quantity
      from public.stock_balances b left join public.stock_lots l on l.id = b.lot_id
     where b.workspace_id = p_workspace_id and b.item_id = p_item_id and b.location_id = p_location_id
       and b.variant_id is not distinct from p_variant_id and b.quantity > 0
     order by (b.lot_id is not null), l.expires_on nulls last, l.created_datetime
  loop
    exit when v_left <= 0;
    v_take := least(r.quantity, v_left);
    v_lots := v_lots || jsonb_build_array(jsonb_build_object(
      'lot_id', r.lot_id, 'lot_code', r.lot_code, 'expires_on', r.expires_on,
      'expired', coalesce(r.expires_on < v_today, false), 'available', r.quantity, 'take', v_take));
    v_left := v_left - v_take;
  end loop;
  return jsonb_build_object('lots', v_lots, 'short', greatest(v_left, 0));
end;
$function$
