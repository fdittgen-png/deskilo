-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_resolve_codes_v1(p_workspace_id uuid, p_codes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int;
  v_d record;
  v_code text;
  v_r jsonb;
  v_t public.stock_tags;
  v_u public.stock_tagged_units;
  v_l public.stock_locations;
  v_out jsonb := '[]'::jsonb;
begin
  perform public.stock_read_actor(p_workspace_id);
  if p_codes is null then
    raise exception 'a read names its codes' using errcode = 'DKG07';
  end if;
  v_limit := coalesce((public.setting_value(p_workspace_id, 'stock.tag_read_max_tags') #>> '{}')::int, 500);
  -- a read keeps at most the setting's tags: what a client repeats is bounded, never without limit
  if coalesce(array_length(p_codes, 1), 0) > v_limit * 5 then
    raise exception 'a read sends at most % codes', v_limit * 5 using errcode = 'DKG07';
  end if;
  select * into v_d from public.stock_read_distinct(p_codes, v_limit);
  foreach v_code in array v_d.p_distinct loop
    v_r := public.stock_resolve_code_v1(p_workspace_id, v_code) || jsonb_build_object('input', v_code);
    if v_r ->> 'kind' = 'tag' and v_r #>> '{tag,owner_kind}' = 'piece' then
      select g.* into v_t from public.stock_tags g
       where g.workspace_id = p_workspace_id and g.code = v_r ->> 'code' and g.state = 'active' and g.owner_kind = 'piece';
      select * into v_u from public.stock_tagged_units u where u.id = v_t.piece_id and u.workspace_id = p_workspace_id;
      if v_u.id is not null then
        select * into v_l from public.stock_locations z where z.id = v_u.location_id;
        v_r := v_r || jsonb_build_object('piece', jsonb_build_object('id', v_u.id, 'state', v_u.state, 'item_id', v_u.item_id,
          'variant_id', v_u.variant_id, 'lot_id', v_u.lot_id,
          'place', jsonb_build_object('id', v_l.id, 'code', v_l.code, 'name', v_l.name)));
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_r);
  end loop;
  return jsonb_build_object('received', coalesce(array_length(p_codes, 1), 0), 'distinct', coalesce(array_length(v_d.p_distinct, 1), 0),
    'limit', v_limit, 'truncated', v_d.p_more, 'results', v_out, 'invalid', public.stock_read_invalid(p_codes));
end;
$function$
