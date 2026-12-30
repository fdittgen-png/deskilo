-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_transfer_receive_v1(p_workspace_id uuid, p_request_id uuid, p_transfer_id uuid, p_lines jsonb)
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
  v_tr public.stock_transfers;
  e jsonb;
  i int := 0;
  v_line public.stock_transfer_lines;
  v_qty numeric;
  v_to uuid;
  v_lines jsonb := '[]'::jsonb;
  v_moves jsonb;
  v_open boolean;
  v_out jsonb;
begin
  perform public.stock_command_args(p_request_id, p_lines);
  v_digest := md5(coalesce(p_transfer_id::text, '') || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_transfer_receive', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_tr from public.stock_transfers where id = p_transfer_id and workspace_id = p_workspace_id for update;
  if v_tr.id is null then perform public.stock_config_refuse('transfer', 'transfer_unknown'); end if;
  for e in select value from jsonb_array_elements(p_lines) loop
    i := i + 1;
    if coalesce(e ->> 'line_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      perform public.stock_config_refuse(format('lines[%s].line_id', i - 1), 'transfer_unknown');
    end if;
    select * into v_line from public.stock_transfer_lines
     where id = (e ->> 'line_id')::uuid and transfer_id = v_tr.id for update;
    if v_line.id is null then
      perform public.stock_config_refuse(format('lines[%s].line_id', i - 1), 'transfer_unknown');
    end if;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    v_qty := (e ->> 'quantity')::numeric;
    if v_qty > v_line.loaded - v_line.received then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'receive_over');
    end if;
    v_to := case when coalesce(e ->> 'to', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                 then (e ->> 'to')::uuid else v_tr.to_location_id end;
    -- a real place of the destination's own site
    if not exists (select 1 from public.stock_locations l
         where l.id = v_to and l.workspace_id = p_workspace_id and l.active
           and not public.stock_place_is_virtual(l.id) and l.id <> v_transit)
       or public.stock_site_of(v_to) is distinct from public.stock_site_of(v_tr.to_location_id) then
      perform public.stock_config_refuse(format('lines[%s].to', i - 1), 'wrong_site');
    end if;
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'item_id', v_line.item_id, 'variant_id', v_line.variant_id, 'lot_id', v_line.lot_id,
      'quantity', v_qty::text, 'from', v_transit, 'to', v_to));
    update public.stock_transfer_lines set received = received + v_qty where id = v_line.id;
  end loop;
  v_moves := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_lines, 'transfer', public.business_now(p_workspace_id), '{}'::jsonb, 'transfer_receive');
  select exists (select 1 from public.stock_transfer_lines x where x.transfer_id = v_tr.id and x.received < x.loaded) into v_open;
  update public.stock_transfers
     set status = case when v_open then 'partly_received' else 'received' end, revision = revision + 1
   where id = v_tr.id;
  v_out := jsonb_build_object('request_id', p_request_id, 'transfer_id', v_tr.id,
    'status', case when v_open then 'partly_received' else 'received' end, 'movements', v_moves);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_transfer_receive', v_digest, v_out);
end;
$function$
