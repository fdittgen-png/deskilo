-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_leave_paid(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_receipt_id uuid, p_till_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r jsonb;
  c jsonb;
  u jsonb;
  b record;
  v_no int := 0;
  v_step int;
  v_line jsonb;
  v_comps jsonb;
  v_line_id uuid;
  v_main uuid;
  v_places uuid[];
  v_item public.services;
  v_variant uuid;
  v_lot uuid;
  v_qty numeric;
  v_left numeric;
  v_take numeric;
  v_code text;
  v_reason text;
  v_day date := public.counter_sale_day(p_workspace_id);
  v_ledger boolean := public.feature_effective(p_workspace_id, 'stockManagement');
begin
  for r in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    continue when r #>> '{line,supply}' is distinct from 'goods';
    v_line := r || jsonb_build_object('line_no', v_no);
    v_code := null;
    begin
      perform public.counter_goods_move(p_workspace_id, p_me, md5(p_request_id::text || ':line:' || v_no)::uuid, p_receipt_id,
        public.counter_goods_plan(p_workspace_id, p_receipt_id, p_till_id, jsonb_build_array(v_line)));
      continue;
    exception when sqlstate 'DK000' then
      -- a refusal of the stock is written down below; a fault stops the sale as anywhere else
      v_code := sqlstate;
    end;
    select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_no;
    v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
    v_variant := nullif(r #>> '{input,variant_id}', '')::uuid;
    v_places := case when v_main is null then '{}'::uuid[]
                     when nullif(r #>> '{input,from_location_id}', '') is not null then array[v_main]
                     else array(select t.id from public.stock_place_tree(p_workspace_id, v_main) with ordinality t (id, depth, ord) order by t.ord) end;
    -- what the line is made of, in the unit each article is kept in; a line nobody can take apart stands as it was sold
    v_comps := null;
    begin
      if exists (select 1 from public.item_composition_in_use((r ->> 'item_id')::uuid, v_variant, v_day)) then
        select jsonb_agg(jsonb_build_object('item_id', s.item_id, 'variant_id', s.variant_id, 'quantity', s.quantity, 'composition_id', s.composition_id))
          into v_comps
          from public.sold_components((r ->> 'item_id')::uuid, v_variant, r #>> '{line,commercial,unit,code}', (r #>> '{line,commercial,quantity}')::numeric, v_day) s;
      else
        v_comps := jsonb_build_array(jsonb_build_object('item_id', r -> 'item_id', 'variant_id', v_variant, 'own', true,
          'quantity', public.stock_to_inventory((r ->> 'item_id')::uuid, r #>> '{line,commercial,unit,code}', (r #>> '{line,commercial,quantity}')::numeric)));
      end if;
    exception when sqlstate 'DK000' then
      null; -- v_comps stays empty: the line is written down whole
    end;
    if v_comps is null or r #>> '{line,kind}' = 'deposit_return' then
      v_comps := jsonb_build_array(jsonb_build_object('item_id', r -> 'item_id', 'variant_id', v_variant, 'whole', true,
        'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}'));
    end if;
    for c in select value from jsonb_array_elements(v_comps) loop
      select * into v_item from public.services s where s.id = (c ->> 'item_id')::uuid and s.workspace_id = p_workspace_id;
      v_qty := (c ->> 'quantity')::numeric;
      v_left := v_qty;
      v_step := 0;
      -- a lot is the line's own, never a component's
      v_lot := case when c ? 'composition_id' then null
                    else (select l.id from public.stock_lots l where l.workspace_id = p_workspace_id and l.id::text = lower(r #>> '{input,lot_id}')) end;
      v_reason := case when not v_ledger then 'ledger_off' when v_main is null then 'no_place'
                       when not v_item.stockable then 'not_kept' when v_code in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'piece'
                       when v_lot is not null then 'lot' when v_code = 'DKG03' then 'not_enough' else 'refused' end;
      if v_ledger and v_main is not null and v_item.stockable and not c ? 'whole' then
        if c ? 'own' and jsonb_typeof(r #> '{input,units}') = 'array' then
          -- named pieces go one by one: those still here leave, each one gone is written down by its name
          for u in select value from jsonb_array_elements(r #> '{input,units}') loop
            exit when v_left <= 0;
            v_step := v_step + 1;
            v_take := least(v_left, 1);
            begin
              perform public.counter_goods_move(p_workspace_id, p_me, md5(p_request_id::text || ':line:' || v_no || ':piece:' || v_step)::uuid, p_receipt_id,
                public.counter_goods_plan(p_workspace_id, p_receipt_id, p_till_id, jsonb_build_array(
                  jsonb_set(jsonb_set(jsonb_set(v_line, '{line,commercial,quantity}', '"1"'), '{line,commercial,unit,code}', to_jsonb(v_item.inventory_unit)),
                            '{input,units}', jsonb_build_array(u)))));
            exception when sqlstate 'DK000' then
              insert into public.counter_goods_short (workspace_id, receipt_id, receipt_line_id, item_id, variant_id, lot_id, piece, location_id, quantity, unit, reason)
              values (p_workspace_id, p_receipt_id, v_line_id, v_item.id, v_variant, v_lot, left(coalesce(nullif(u ->> 'tag', ''), u ->> 'piece_id'), 200),
                      v_main, v_take, v_item.inventory_unit, 'piece');
            end;
            v_left := v_left - v_take;
          end loop;
        else
          -- by place, the selling place first; an article kept by lot leaves lot by lot, the first to expire first, and
          -- none past its date unless the line named it
          for b in
            select s.location_id as place, case when v_item.tracking <> 'none' or v_lot is not null then s.lot_id end as lot,
                   sum(greatest(public.stock_hu_loose(p_workspace_id, v_item.id, s.variant_id, s.lot_id, s.location_id), 0)) as quantity
              from public.stock_balances s
              join unnest(v_places) with ordinality pl (id, ord) on pl.id = s.location_id
              left join public.stock_lots l on l.id = s.lot_id
             where s.workspace_id = p_workspace_id and s.item_id = v_item.id
               and s.variant_id is not distinct from nullif(c ->> 'variant_id', '')::uuid and s.quantity > 0
               and (v_lot is null or s.lot_id = v_lot)
               and (v_lot is not null or v_item.tracking = 'none' or l.id is null or not public.stock_lot_expired(l.id, v_day))
             group by 1, 2 order by min(l.expires_on) nulls last, min(pl.ord), min(l.created_datetime), 2 -- real time: which lot was recorded first
          loop
            exit when v_left <= 0;
            continue when b.quantity <= 0;
            v_take := least(b.quantity, v_left);
            v_step := v_step + 1;
            begin
              -- the goods are in the customer's hands: a date passed since is no reason to leave them on the shelf's books
              perform public.counter_goods_move(p_workspace_id, p_me,
                md5(p_request_id::text || ':line:' || v_no || ':' || v_item.id || ':' || v_step)::uuid, p_receipt_id,
                jsonb_build_object('back', '[]'::jsonb, 'goods', jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
                  'item_id', v_item.id, 'variant_id', nullif(c ->> 'variant_id', ''), 'quantity', trim_scale(v_take)::text, 'unit', v_item.inventory_unit,
                  'from', b.place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', b.lot, 'expired_ack', true,
                  'composition_id', c ->> 'composition_id', 'counter_line_id', v_line_id)))));
              v_left := v_left - v_take;
            exception when sqlstate 'DK000' then
              null; -- this place gives nothing: the next one is tried
            end;
          end loop;
        end if;
      end if;
      if v_left > 0 then
        insert into public.counter_goods_short (workspace_id, receipt_id, receipt_line_id, item_id, variant_id, lot_id, location_id, direction, quantity, unit, reason)
        values (p_workspace_id, p_receipt_id, v_line_id, v_item.id, nullif(c ->> 'variant_id', '')::uuid, v_lot, v_main,
                case when r #>> '{line,kind}' = 'deposit_return' then 'back' else 'out' end, v_left, coalesce(c ->> 'unit', v_item.inventory_unit), v_reason);
      end if;
    end loop;
  end loop;
end;
$function$
