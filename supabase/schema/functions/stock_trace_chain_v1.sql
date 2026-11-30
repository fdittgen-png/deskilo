-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_chain_v1(p_workspace_id uuid, p_lot_id uuid DEFAULT NULL::uuid, p_piece_id uuid DEFAULT NULL::uuid, p_movement_id uuid DEFAULT NULL::uuid, p_counter_line_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_lot uuid := p_lot_id;
  v_piece public.stock_tagged_units;
  v_move public.stock_movements;
  v_ids uuid[];
  v_steps jsonb;
  v_total int;
  v_subject text;
  v_tags boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed to read the trace' using errcode = 'DKN01';
  end if;
  if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the trace' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'the stock is not used here' using errcode = 'DKG01';
  end if;
  if num_nonnulls(p_lot_id, p_piece_id, p_movement_id, p_counter_line_id) <> 1 then
    perform public.stock_config_refuse('subject', 'one_subject');
  end if;
  v_tags := public.feature_effective(p_workspace_id, 'stockTags');
  if p_piece_id is not null and not v_tags then
    raise exception 'the tags are not used here' using errcode = 'DKG01';
  end if;

  if p_piece_id is not null then
    select * into v_piece from public.stock_tagged_units where id = p_piece_id and workspace_id = p_workspace_id;
    if v_piece.id is null then perform public.stock_config_refuse('piece_id', 'unknown'); end if;
    v_subject := 'piece';
    v_lot := v_piece.lot_id;
    select array_agg(l.movement_id) into v_ids from public.stock_movement_units l where l.unit_id = v_piece.id;
  elsif p_movement_id is not null then
    select * into v_move from public.stock_movements where id = p_movement_id and workspace_id = p_workspace_id;
    if v_move.id is null then perform public.stock_config_refuse('movement_id', 'unknown'); end if;
    v_subject := 'movement';
    v_lot := v_move.lot_id;
    if v_lot is null then v_ids := array[v_move.id]; end if;
  elsif p_counter_line_id is not null then
    v_subject := 'sale_line';
    select array_agg(m.id) into v_ids from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.counter_line_id = p_counter_line_id;
    if v_ids is null then perform public.stock_config_refuse('counter_line_id', 'unknown'); end if;
  else
    v_subject := 'lot';
    if not exists (select 1 from public.stock_lots where id = p_lot_id and workspace_id = p_workspace_id) then
      perform public.stock_config_refuse('lot_id', 'unknown');
    end if;
  end if;

  -- the steps: a piece's own movements; else the lot's; else the movements named
  with chosen as (
    select m.id, row_number() over (order by m.occurred_at, m.created_datetime, m.line_no, m.part) rn
      from public.stock_movements m
     where m.workspace_id = p_workspace_id
       and case when v_subject in ('piece', 'sale_line') or (v_subject = 'movement' and v_lot is null) then m.id = any (coalesce(v_ids, array[]::uuid[]))
                else m.lot_id = v_lot end
  )
  select count(*)::int,
         coalesce(jsonb_agg(public.stock_trace_step(p_workspace_id, m) order by c.rn) filter (where c.rn <= v_limit), '[]'::jsonb)
    into v_total, v_steps
    from chosen c join public.stock_movements m on m.id = c.id;

  return jsonb_strip_nulls(jsonb_build_object(
    'subject', v_subject,
    'lot', (select jsonb_build_object('id', l.id, 'item_id', l.item_id, 'variant_id', l.variant_id, 'code', l.lot_code,
                                      'label_code', l.label_code, 'expires_on', l.expires_on)
              from public.stock_lots l where l.id = v_lot and l.workspace_id = p_workspace_id),
    'piece', case when v_piece.id is not null and v_tags then jsonb_build_object(
               'id', v_piece.id, 'state', v_piece.state,
               'place', (select jsonb_build_object('id', z.id, 'code', z.code, 'kind', z.kind) from public.stock_locations z where z.id = v_piece.location_id),
               'tag', (select t.code from public.stock_tags t where t.piece_id = v_piece.id and t.state = 'active' order by t.code limit 1)) end,
    -- backwards from a sale: the lots and pieces the line took
    'took', case when v_subject = 'sale_line' then (
               select jsonb_build_object(
                 'lots', coalesce((select jsonb_agg(distinct m.lot_id) from public.stock_movements m where m.id = any (v_ids) and m.lot_id is not null), '[]'::jsonb),
                 'pieces', case when v_tags then coalesce((select jsonb_agg(l.unit_id order by l.unit_id) from public.stock_movement_units l where l.movement_id = any (v_ids)), '[]'::jsonb) end,
                 -- #4436: the track IDs the line took, the lot codes with their quantities and the pieces' tags
                 'tracks', public.stock_tracks_of(p_workspace_id, v_ids))) end,
    -- where the lot came in: its delivery when it was received against an order, else its first arrival
    'origin', (select public.stock_trace_step(p_workspace_id, m) from public.stock_movements m
                join public.stock_locations z on z.id = m.from_location_id
                where v_lot is not null and m.workspace_id = p_workspace_id and m.lot_id = v_lot
                  and (m.receipt_line_id is not null or z.kind in ('supplier', 'opening'))
                order by (m.receipt_line_id is null), m.occurred_at, m.created_datetime, m.line_no, m.part limit 1),
    'steps', v_steps,
    'truncated', v_total > v_limit
  ));
end;
$function$
