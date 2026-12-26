-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_unit_codes(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '{}'::jsonb;
  v_seen text[] := '{}';
  v_line jsonb;
  v_sent jsonb;
  v_codes text[];
  v_code text;
  v_qty numeric;
  v_needed numeric;
  v_no integer;
  v_reason text;
  v_more jsonb;
  e jsonb;
  r record;
begin
  for r in select l.value as line, a.*
             from jsonb_array_elements(p_lines) l
             left join public.goods_delivery_unit_codes_asked(p_workspace_id, p_source_kind, p_source_id) a
               on a.line_id = nullif(l.value ->> 'line_id', '')::uuid::text
            order by l.value ->> 'line_id' loop
    v_line := jsonb_build_object('line_id', nullif(r.line ->> 'line_id', '')::uuid);
    v_sent := case when coalesce(jsonb_typeof(r.line -> 'unit_codes'), 'null') = 'null' then '[]'::jsonb else r.line -> 'unit_codes' end;
    if r.line_id is null then
      if v_sent <> '[]'::jsonb then
        perform public.refuse('DKJ10', v_line || '{"pick": 1, "reason": "unit_codes_not_asked"}', 'no codes are asked for on this line');
      end if;
      continue;
    end if;
    v_qty := nullif(r.line ->> 'quantity', '')::numeric;
    continue when v_qty is null or v_qty <= 0;
    if jsonb_typeof(v_sent) <> 'array' then
      perform public.refuse('DKJ10', v_line || '{"pick": 1, "reason": "unit_codes_malformed"}', 'the codes of the units are a list of texts');
    end if;
    -- a code of a unit is chosen for lines in that unit alone, so their quantity counts it already; rounded as deliver_goods_v1
    -- rounds what moves, since a unit of three pieces does not divide exactly
    v_needed := round(case when r.code_unit is not null then v_qty else public.stock_to_inventory(r.item_id, r.line_unit, v_qty) end, 6);
    if v_needed <> trunc(v_needed) then
      perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', 1, 'reason', 'unit_codes_not_whole', 'needed', trim_scale(v_needed)::text),
        'a part of a unit bears no code');
    end if;
    if jsonb_array_length(v_sent) <> v_needed then
      perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', 1, 'reason', 'unit_codes_count',
        'named', jsonb_array_length(v_sent)::text, 'needed', trim_scale(v_needed)::text), 'each unit bears a code of its own');
    end if;
    v_no := 0;
    v_codes := '{}';
    for e in select value from jsonb_array_elements(v_sent) loop
      v_no := v_no + 1;
      v_code := btrim(e #>> '{}');
      v_reason := case when jsonb_typeof(e) <> 'string' then 'unit_codes_malformed'
                       when v_code = '' then 'unit_code_empty'
                       when char_length(v_code) > 96 then 'unit_code_too_long'
                       when v_code = any (v_seen) then 'unit_code_twice' end;
      if v_reason is not null then
        v_more := case when v_reason = 'unit_code_twice' then jsonb_build_object('code', v_code) else '{}'::jsonb end;
        perform public.refuse('DKJ10', v_line || jsonb_build_object('pick', v_no, 'reason', v_reason) || v_more,
          'this code cannot stand on a unit of the delivery');
      end if;
      v_seen := v_seen || v_code;
      v_codes := v_codes || v_code;
    end loop;
    v_out := v_out || jsonb_build_object(r.line_id, to_jsonb(v_codes));
  end loop;
  return v_out;
end;
$function$
