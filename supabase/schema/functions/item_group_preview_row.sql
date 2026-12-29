-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_preview_row(p_item services, p_param text, p_what text, p_old jsonb[], p_new jsonb[], p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_stem text := substring(p_param from '^(.*_factor)_(num|den)$');
  v_values jsonb[] := array[]::jsonb[];
  v_levels jsonb[];
  v_num jsonb;
  v_den jsonb;
begin
  for n in 1 .. 2 loop
    v_levels := case when n = 1 then p_old else p_new end;
    if v_stem is null then
      v_values[n] := public.item_chain_pick(v_levels, p_param);
    else
      v_num := public.item_chain_pick(v_levels, v_stem || '_num');
      v_den := public.item_chain_pick(v_levels, v_stem || '_den');
      v_values[n] := case when v_num is null or v_den is null then null
                          when v_den = '1'::jsonb then to_jsonb(v_num #>> '{}')
                          else to_jsonb((v_num #>> '{}') || '/' || (v_den #>> '{}')) end;
    end if;
  end loop;
  return jsonb_build_object('item_id', p_item.id, 'item', p_item.name, 'parameter', p_param, 'what', p_what,
    'old', v_values[1], 'new', v_values[2], 'reason', p_reason);
end;
$function$
