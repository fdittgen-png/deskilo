-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_repack_v1(p_workspace_id uuid, p_request_id uuid, p_sources jsonb, p_targets jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_repack uuid;
  v_place uuid;
  v_loc uuid;
  s jsonb;
  t jsonb;
  l jsonb;
  u record;
  v_unit public.stock_handling_units;
  v_line public.stock_handling_unit_lines;
  v_item uuid;
  v_var uuid;
  v_lot uuid;
  v_qty numeric;
  v_new uuid;
  v_new_ids uuid[] := array[]::uuid[];
  v_touched uuid[] := array[]::uuid[];
  v_out_pieces uuid[] := array[]::uuid[];
  v_in_pieces uuid[] := array[]::uuid[];
  v_pid uuid;
  v_serial boolean;
  v_diff record;
begin
  perform public.stock_hu_require(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_sources), '') <> 'array' or coalesce(jsonb_typeof(p_targets), '') <> 'array'
     or jsonb_array_length(p_sources) not between 1 and 200 or jsonb_array_length(p_targets) not between 1 and 200 then
    perform public.refuse('DKG07', null, 'a repack has a request id, 1 to 200 sources and 1 to 200 targets');
  end if;
  v_digest := md5('hu_repack|' || p_sources::text || '|' || p_targets::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_hu_repack', v_digest);
  if v_done is not null then return v_done; end if;
  -- the items of every line, then the source units, each locked in id order so that opposing repacks cannot deadlock
  perform public.stock_hu_lock_items(p_workspace_id, p_sources || (select coalesce(jsonb_agg(tl.value), '[]'::jsonb) from jsonb_array_elements(p_targets) tg,
    jsonb_array_elements(case when jsonb_typeof(tg.value -> 'lines') = 'array' then tg.value -> 'lines' else '[]'::jsonb end) tl));
  perform 1 from public.stock_handling_units
   where workspace_id = p_workspace_id
     and id in (select public.stock_hu_uuid(x ->> 'unit_id', 'unit_id') from jsonb_array_elements(p_sources) x where nullif(x ->> 'unit_id', '') is not null)
   order by id for update;
  insert into public.stock_repacks (workspace_id, request_id, made_by) values (p_workspace_id, p_request_id, v_me) returning id into v_repack;

  for s in select value from jsonb_array_elements(p_sources) loop
    v_item := public.stock_hu_uuid(s ->> 'item_id', 'item_id');
    v_var := public.stock_hu_uuid(s ->> 'variant_id', 'variant_id');
    v_lot := public.stock_hu_uuid(s ->> 'lot_id', 'lot_id');
    if coalesce(s ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (s ->> 'quantity')::numeric <= 0 then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'quantity', 'item_id', v_item), 'a quantity is a positive number');
    end if;
    v_qty := (s ->> 'quantity')::numeric;
    v_serial := exists (select 1 from public.services where id = v_item and workspace_id = p_workspace_id and tracking = 'serial');
    if nullif(s ->> 'unit_id', '') is not null then
      v_unit := public.stock_hu_lock(p_workspace_id, public.stock_hu_uuid(s ->> 'unit_id', 'unit_id'),
        case when s ? 'revision' then (s ->> 'revision')::int end);
      v_loc := v_unit.location_id;
      select * into v_line from public.stock_handling_unit_lines
       where unit_id = v_unit.id and item_id = v_item and variant_id is not distinct from v_var and lot_id is not distinct from v_lot for update;
      if v_line.id is null or v_line.quantity < v_qty then
        perform public.refuse('DKG28', jsonb_build_object('reason', 'not_in_unit', 'unit_id', v_unit.id, 'item_id', v_item,
          'have', coalesce(v_line.quantity, 0), 'asked', v_qty), 'the unit does not hold that much of it');
      end if;
      if v_serial then
        if coalesce(jsonb_typeof(s -> 'units'), '') <> 'array' or jsonb_array_length(s -> 'units') <> v_qty then
          perform public.refuse('DKG28', jsonb_build_object('reason', 'pieces', 'item_id', v_item), 'a piece-tracked line names its pieces');
        end if;
        for u in select value from jsonb_array_elements(s -> 'units') loop
          v_pid := public.stock_hu_uuid(u.value ->> 'piece_id', 'piece_id');
          delete from public.stock_handling_unit_pieces where piece_id = v_pid and unit_line_id = v_line.id;
          if not found then
            perform public.refuse('DKG28', jsonb_build_object('reason', 'not_in_unit', 'unit_id', v_unit.id, 'piece_id', v_pid), 'the piece is not in this unit');
          end if;
          v_out_pieces := v_out_pieces || v_pid;
          insert into public.stock_repack_lines (workspace_id, repack_id, direction, unit_id, item_id, variant_id, lot_id, quantity, piece_id)
          values (p_workspace_id, v_repack, 'out', v_unit.id, v_item, v_var, v_lot, 1, v_pid);
        end loop;
      else
        insert into public.stock_repack_lines (workspace_id, repack_id, direction, unit_id, item_id, variant_id, lot_id, quantity)
        values (p_workspace_id, v_repack, 'out', v_unit.id, v_item, v_var, v_lot, v_qty);
      end if;
      if v_line.quantity = v_qty then
        delete from public.stock_handling_unit_lines where id = v_line.id;
      else
        update public.stock_handling_unit_lines set quantity = quantity - v_qty where id = v_line.id;
      end if;
      v_touched := v_touched || v_unit.id;
    else
      v_loc := public.stock_hu_uuid(s ->> 'location_id', 'location_id');
      if v_serial then
        if coalesce(jsonb_typeof(s -> 'units'), '') <> 'array' or jsonb_array_length(s -> 'units') <> v_qty then
          perform public.refuse('DKG28', jsonb_build_object('reason', 'pieces', 'item_id', v_item), 'a piece-tracked line names its pieces');
        end if;
        for u in select value from jsonb_array_elements(s -> 'units') loop
          v_pid := public.stock_hu_uuid(u.value ->> 'piece_id', 'piece_id');
          v_out_pieces := v_out_pieces || v_pid;
          insert into public.stock_repack_lines (workspace_id, repack_id, direction, item_id, variant_id, lot_id, quantity, piece_id)
          values (p_workspace_id, v_repack, 'out', v_item, v_var, v_lot, 1, v_pid);
        end loop;
      else
        if v_qty > public.stock_hu_loose(p_workspace_id, v_item, v_var, v_lot, v_loc) then
          perform public.refuse('DKG03', jsonb_build_object('item_id', v_item, 'location_id', v_loc,
            'have', public.stock_hu_loose(p_workspace_id, v_item, v_var, v_lot, v_loc), 'asked', v_qty), 'not that much loose here');
        end if;
        insert into public.stock_repack_lines (workspace_id, repack_id, direction, item_id, variant_id, lot_id, quantity)
        values (p_workspace_id, v_repack, 'out', v_item, v_var, v_lot, v_qty);
      end if;
    end if;
    if v_place is null then v_place := v_loc;
    elsif v_place <> v_loc then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'one_place', 'location_id', v_loc), 'a repack happens at one place');
    end if;
  end loop;

  -- what the sources held is now loose: the targets claim it again
  for t in select value from jsonb_array_elements(p_targets) loop
    if public.stock_hu_uuid(t ->> 'location_id', 'location_id') is distinct from v_place then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'one_place', 'location_id', t ->> 'location_id'), 'a repack happens at one place');
    end if;
    begin
      insert into public.stock_handling_units (workspace_id, code, label_code, kind, location_id)
      values (p_workspace_id, btrim(coalesce(t ->> 'code', '')), nullif(btrim(coalesce(t ->> 'label_code', '')), ''),
              coalesce(nullif(t ->> 'kind', ''), 'box'), v_place)
      returning id into v_new;
    exception
      when unique_violation then
        perform public.refuse('DKG29', jsonb_build_object('code', t ->> 'code'), 'this unit code is taken');
      when check_violation then
        perform public.refuse('DKG28', jsonb_build_object('reason', 'unit'), 'a unit needs a code and a known kind');
    end;
    v_new_ids := v_new_ids || v_new;
    if coalesce(jsonb_typeof(t -> 'lines'), '') <> 'array' or jsonb_array_length(t -> 'lines') not between 1 and 200 then
      perform public.refuse('DKG07', null, 'a unit has 1 to 200 lines');
    end if;
    for l in select value from jsonb_array_elements(t -> 'lines') loop
      perform public.stock_hu_add_line(p_workspace_id, v_new, v_place, l);
      v_item := public.stock_hu_uuid(l ->> 'item_id', 'item_id');
      v_var := public.stock_hu_uuid(l ->> 'variant_id', 'variant_id');
      v_lot := public.stock_hu_uuid(l ->> 'lot_id', 'lot_id');
      if l ? 'units' then
        for u in select value from jsonb_array_elements(l -> 'units') loop
          v_pid := public.stock_hu_uuid(u.value ->> 'piece_id', 'piece_id');
          v_in_pieces := v_in_pieces || v_pid;
          insert into public.stock_repack_lines (workspace_id, repack_id, direction, unit_id, item_id, variant_id, lot_id, quantity, piece_id)
          values (p_workspace_id, v_repack, 'in', v_new, v_item, v_var, v_lot, 1, v_pid);
        end loop;
      else
        insert into public.stock_repack_lines (workspace_id, repack_id, direction, unit_id, item_id, variant_id, lot_id, quantity)
        values (p_workspace_id, v_repack, 'in', v_new, v_item, v_var, v_lot, (l ->> 'quantity')::numeric);
      end if;
    end loop;
  end loop;

  -- what went out equals what came in, per item, variant and lot, and the pieces are the same pieces
  select x.item_id, x.variant_id, x.lot_id, x.q_out, x.q_in into v_diff from (
    select item_id, variant_id, lot_id,
           coalesce(sum(quantity) filter (where direction = 'out'), 0) as q_out,
           coalesce(sum(quantity) filter (where direction = 'in'), 0) as q_in
      from public.stock_repack_lines where workspace_id = p_workspace_id and repack_id = v_repack group by 1, 2, 3) x
   where x.q_out <> x.q_in limit 1;
  if v_diff.item_id is not null
     or (select array_agg(p order by p) from unnest(v_out_pieces) p) is distinct from (select array_agg(p order by p) from unnest(v_in_pieces) p) then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'conservation', 'item_id', v_diff.item_id, 'out', v_diff.q_out, 'in', v_diff.q_in),
      'a repack puts in exactly what it took out');
  end if;
  update public.stock_handling_units set revision = revision + 1,
         state = case when exists (select 1 from public.stock_handling_unit_lines x where x.unit_id = stock_handling_units.id) then state else 'unpacked' end
   where workspace_id = p_workspace_id and id = any (v_touched);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_hu_repack', v_digest,
    jsonb_build_object('request_id', p_request_id, 'repack_id', v_repack,
      'units', (select coalesce(jsonb_agg(public.stock_hu_json(p_workspace_id, i) order by i), '[]'::jsonb) from unnest(v_new_ids) i)));
end;
$function$
