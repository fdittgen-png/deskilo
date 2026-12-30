-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_move_v1(p_workspace_id uuid, p_request_id uuid, p_unit_id uuid, p_to uuid, p_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_u public.stock_handling_units;
  v_ids uuid[];
  v_lines jsonb := '[]'::jsonb;
  v_owner uuid[] := array[]::uuid[];
  r record;
  v_pieces jsonb;
  v_out jsonb;
  m jsonb;
begin
  perform public.stock_hu_require(p_workspace_id);
  if p_request_id is null or p_to is null then
    perform public.refuse('DKG07', null, 'a move has a request id and a place');
  end if;
  v_digest := md5('hu_move|' || p_unit_id::text || '|' || p_to::text || '|' || coalesce(p_revision::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_hu_move', v_digest);
  if v_done is not null then return v_done; end if;
  v_u := public.stock_hu_lock(p_workspace_id, p_unit_id, p_revision);
  if v_u.parent_unit_id is not null then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'nested', 'parent_unit_id', v_u.parent_unit_id), 'a nested unit moves with its parent');
  end if;
  if not exists (select 1 from public.stock_locations where id = p_to and workspace_id = p_workspace_id and active) then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'place'), 'a unit goes to an active place of this business');
  end if;
  if p_to = v_u.location_id then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'same_place', 'location_id', p_to), 'the unit is already there');
  end if;
  select array_agg(id order by id) into v_ids from (
    select v_u.id as id union all
    select c.id from public.stock_handling_units c
     where c.workspace_id = p_workspace_id and c.parent_unit_id = v_u.id and c.state = 'open') x;
  perform 1 from public.stock_handling_units where id = any (v_ids) order by id for update;
  for r in
    select l.*, un.id as uid, un.location_id as loc
      from public.stock_handling_unit_lines l
      join public.stock_handling_units un on un.workspace_id = l.workspace_id and un.id = l.unit_id
     where l.workspace_id = p_workspace_id and un.id = any (v_ids)
     order by un.id, l.item_id, l.id
  loop
    select coalesce(jsonb_agg(jsonb_build_object('piece_id', p.piece_id) order by p.piece_id), null) into v_pieces
      from public.stock_handling_unit_pieces p where p.unit_line_id = r.id;
    v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'item_id', r.item_id, 'variant_id', r.variant_id, 'lot_id', r.lot_id, 'from', r.loc, 'to', p_to,
      'quantity', r.quantity, 'units', v_pieces)));
    v_owner := v_owner || r.uid;
  end loop;
  if jsonb_array_length(v_lines) > 0 then
    v_out := public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_lines, 'transfer', public.business_now(p_workspace_id), '{}'::jsonb, 'generic');
    for m in select value from jsonb_array_elements(v_out) loop
      insert into public.stock_movement_handling_units (workspace_id, movement_id, unit_id)
      values (p_workspace_id, (m ->> 'id')::uuid, v_owner[(m ->> 'line_no')::int])
      on conflict do nothing;
    end loop;
  else
    v_out := '[]'::jsonb;
  end if;
  update public.stock_handling_units set location_id = p_to, revision = revision + 1 where id = any (v_ids) and workspace_id = p_workspace_id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_hu_move', v_digest,
    jsonb_build_object('request_id', p_request_id, 'movements', v_out, 'unit', public.stock_hu_json(p_workspace_id, v_u.id)));
end;
$function$
