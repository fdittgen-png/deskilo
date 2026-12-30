-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_transfer_load_v1(p_workspace_id uuid, p_request_id uuid, p_to_location_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_transit uuid := public.stock_transit_place(p_workspace_id);
  v_lines jsonb;
  v_from uuid;
  v_moves jsonb;
  v_transfer uuid;
  v_out jsonb;
  e jsonb;
begin
  perform public.stock_command_args(p_request_id, p_lines);
  v_digest := md5(coalesce(p_to_location_id::text, '') || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_transfer_load', v_digest);
  if v_done is not null then return v_done; end if;
  if p_to_location_id is null or not exists (select 1 from public.stock_locations l
       where l.id = p_to_location_id and l.workspace_id = p_workspace_id and l.active
         and not public.stock_place_is_virtual(l.id) and l.id <> v_transit) then
    perform public.stock_config_refuse('to_location_id', 'location_foreign');
  end if;
  -- one source place per transfer
  if (select count(distinct l ->> 'from') from jsonb_array_elements(p_lines) l) > 1 then
    perform public.stock_config_refuse('lines', 'one_source');
  end if;
  select nullif(p_lines -> 0 ->> 'from', '')::uuid into v_from;
  -- two steps are for goods that change site: inside one site a transfer is one step
  if public.stock_site_of(p_to_location_id) is not distinct from public.stock_site_of(v_from) then
    perform public.stock_config_refuse('to_location_id', 'same_site');
  end if;
  select jsonb_agg(l || jsonb_build_object('to', v_transit)) into v_lines from jsonb_array_elements(p_lines) l;
  v_moves := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_lines, 'transfer', public.business_now(p_workspace_id), '{}'::jsonb, 'transfer_load');
  insert into public.stock_transfers (workspace_id, from_location_id, to_location_id, request_id, loaded_by)
  values (p_workspace_id, v_from, p_to_location_id, p_request_id, v_me)
  returning id into v_transfer;
  insert into public.stock_transfer_lines (workspace_id, transfer_id, item_id, variant_id, lot_id, loaded)
  select p_workspace_id, v_transfer, (m ->> 'item_id')::uuid, nullif(m ->> 'variant_id', '')::uuid,
         nullif(m ->> 'lot_id', '')::uuid, sum((m ->> 'quantity')::numeric)
    from jsonb_array_elements(v_moves) m
   group by 3, 4, 5;
  select jsonb_build_object('request_id', p_request_id, 'transfer_id', v_transfer, 'movements', v_moves,
           'lines', coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'item_id', x.item_id, 'variant_id', x.variant_id,
                      'lot_id', x.lot_id, 'loaded', x.loaded) order by x.id), '[]'::jsonb))
    into v_out from public.stock_transfer_lines x where x.transfer_id = v_transfer;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_transfer_load', v_digest, v_out);
end;
$function$
