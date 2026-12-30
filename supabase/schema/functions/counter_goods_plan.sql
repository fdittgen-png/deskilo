-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_plan(p_workspace_id uuid, p_receipt_id uuid, p_till_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r jsonb;
  p jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_back jsonb := '[]'::jsonb;
  v_main uuid;
  v_gno int := 0;
  v_line_id uuid;
  v_taken jsonb := '{}'::jsonb;
  v_key text;
  v_below boolean;
  v_place uuid;
begin
  for r in select value from jsonb_array_elements(p_lines) loop
    v_gno := coalesce((r ->> 'line_no')::int, v_gno + 1);
    -- a returned deposit comes back into stock, from the customer to the selling place itself
    if r #>> '{line,supply}' = 'goods' and r #>> '{line,kind}' = 'deposit_return' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
      if v_main is null then
        raise exception 'no place to take the goods back to' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_gno;
      v_back := v_back || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', r ->> 'item_id', 'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}',
        'from', public.stock_place(p_workspace_id, 'customer'), 'to', v_main, 'counter_line_id', v_line_id)));
    elsif r #>> '{line,supply}' = 'goods' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, p_till_id));
      if v_main is null then
        raise exception 'no place to take the goods from' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = p_receipt_id and x.line_no = v_gno;
      -- a line that names its place leaves from that place alone; any other from the selling place and every place
      -- below it. What the earlier lines of this sale already take at each place is planned around, not drawn twice
      v_below := nullif(r #>> '{input,from_location_id}', '') is null;
      for p in select value from jsonb_array_elements(public.counter_line_parts(p_workspace_id, (r ->> 'item_id')::uuid,
                 nullif(r #>> '{input,variant_id}', '')::uuid, v_main, r #>> '{line,commercial,quantity}',
                 r #>> '{line,commercial,unit,code}', r -> 'input', v_taken, v_below)) loop
        v_place := coalesce(nullif(p ->> 'from', '')::uuid, v_main);
        if p ? 'taken' then
          v_key := v_place::text || ':' || coalesce(p ->> 'lot_id',
            '-' || coalesce(p ->> 'item_id', r ->> 'item_id')
                || coalesce(case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end, ''));
          v_taken := v_taken || jsonb_build_object(v_key, (coalesce((v_taken ->> v_key)::numeric, 0) + (p ->> 'taken')::numeric)::text);
        end if;
        v_goods := v_goods || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          -- a component of a composed line names itself
          'item_id', coalesce(p ->> 'item_id', r ->> 'item_id'),
          'variant_id', case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end,
          'quantity', p ->> 'quantity', 'unit', p ->> 'unit',
          'from', v_place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', p ->> 'lot_id',
          'units', p -> 'units', 'composition_id', p ->> 'composition_id', 'counter_line_id', v_line_id)));
      end loop;
    end if;
  end loop;
  return jsonb_build_object('goods', v_goods, 'back', v_back);
end;
$function$
