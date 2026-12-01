-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_find_v1(p_workspace_id uuid, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := btrim(coalesce(p_code, ''));
  v_tag text;
  v_tags boolean;
  v_finance boolean;
  v_lots uuid[];
  v_pieces uuid[];
  v_moves uuid[];
  v_sales jsonb;
  v_total int;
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
  if char_length(v_code) not between 1 and 64 then
    perform public.stock_config_refuse('code', 'malformed');
  end if;
  v_tags := public.feature_effective(p_workspace_id, 'stockTags');
  v_finance := public.has_permission(p_workspace_id, 'viewFinances');
  v_tag := public.stock_tag_normalize(v_code);

  select array_agg(l.id) into v_lots from public.stock_lots l
   where l.workspace_id = p_workspace_id and (lower(l.lot_code) = lower(v_code) or l.label_code = v_code);
  if v_tags and v_tag is not null then
    select array_agg(distinct t.piece_id) into v_pieces from public.stock_tags t
     where t.workspace_id = p_workspace_id and t.owner_kind = 'piece' and t.code = v_tag and t.piece_id is not null;
  end if;
  v_lots := coalesce(v_lots, array[]::uuid[]);
  v_pieces := coalesce(v_pieces, array[]::uuid[]);

  -- the sales: the movements to a customer of a counter receipt line that carried the lot or the piece
  select array_agg(m.id) into v_moves from public.stock_movements m
   where m.workspace_id = p_workspace_id and m.reason = 'sale' and m.counter_line_id is not null
     and (m.lot_id = any (v_lots)
          or m.id in (select mu.movement_id from public.stock_movement_units mu where mu.workspace_id = p_workspace_id and mu.unit_id = any (v_pieces)));
  v_moves := coalesce(v_moves, array[]::uuid[]);
  with sold as (
    select m.counter_line_id line_id, m.counter_receipt_id receipt_id, min(m.occurred_at) at, sum(m.quantity) qty,
           row_number() over (order by min(m.occurred_at) desc, m.counter_line_id) rn
      from public.stock_movements m where m.id = any (v_moves)
     group by m.counter_line_id, m.counter_receipt_id
  )
  select count(*)::int,
         coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'at', s.at, 'quantity', trim_scale(s.qty)::text,
           'document', case when v_finance then
               (select jsonb_build_object('kind', 'counter_receipt', 'id', c.id, 'label', c.number, 'line_id', s.line_id)
                  from public.counter_receipts c where c.id = s.receipt_id and c.workspace_id = p_workspace_id)
             else jsonb_build_object('kind', 'counter_receipt', 'state', 'unavailable') end)) order by s.rn) filter (where s.rn <= 50), '[]'::jsonb)
    into v_total, v_sales
    from sold s;

  return jsonb_build_object(
    'code', v_code,
    'lots', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                         'id', l.id, 'item_id', l.item_id, 'item', s.name, 'variant_id', l.variant_id,
                         'code', nullif(l.lot_code, ''), 'label_code', l.label_code, 'expires_on', l.expires_on))
                       order by l.created_datetime, l.id)
                        from (select * from public.stock_lots x where x.id = any (v_lots) order by x.created_datetime, x.id limit 50) l
                        join public.services s on s.id = l.item_id), '[]'::jsonb),
    'pieces', case when v_tags then coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                         'id', u.id, 'item_id', u.item_id, 'item', s.name, 'lot_id', u.lot_id, 'state', u.state, 'tag', v_tag))
                       order by u.id)
                        from (select * from public.stock_tagged_units x where x.id = any (v_pieces) order by x.id limit 50) u
                        join public.services s on s.id = u.item_id), '[]'::jsonb) end,
    'sales', v_sales,
    'truncated', v_total > 50 or cardinality(v_lots) > 50 or cardinality(v_pieces) > 50);
end;
$function$
