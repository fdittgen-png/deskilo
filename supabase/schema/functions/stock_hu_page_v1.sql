-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_page_v1(p_workspace_id uuid, p_location_id uuid DEFAULT NULL::uuid, p_state text DEFAULT 'open'::text, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text;
  v_id uuid;
  v_rows jsonb;
  v_n int;
  v_last jsonb;
begin
  perform public.stock_page_reader(p_workspace_id, p_limit);
  if not public.feature_effective(p_workspace_id, 'stockHandlingUnits') then
    return jsonb_build_object('rows', '[]'::jsonb, 'complete', true, 'next', null);
  end if;
  if p_state is null or p_state not in ('open', 'unpacked', 'retired') then
    raise exception 'invalid state' using errcode = 'DKG09';
  end if;
  if p_after is not null then
    begin
      if p_after ->> 'version' is distinct from '1' then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
      v_code := p_after ->> 'code';
      v_id := (p_after ->> 'id')::uuid;
      if v_code is null or v_id is null then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
    exception when invalid_text_representation then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  select coalesce(jsonb_agg(r.j order by r.code, r.id), '[]'::jsonb), count(*) into v_rows, v_n from (
    select u.code, u.id, public.stock_hu_json(p_workspace_id, u.id)
             || jsonb_build_object('location_code', lo.code, 'lines', (select count(*) from public.stock_handling_unit_lines x where x.unit_id = u.id)) as j
      from public.stock_handling_units u
      join public.stock_locations lo on lo.workspace_id = u.workspace_id and lo.id = u.location_id
     where u.workspace_id = p_workspace_id and u.state = p_state
       and (p_location_id is null or u.location_id = p_location_id)
       and (v_code is null or (u.code, u.id) > (v_code, v_id))
     order by u.code, u.id limit p_limit + 1) r;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;
    v_last := v_rows -> (p_limit - 1);
    return jsonb_build_object('rows', v_rows, 'complete', false, 'next',
      jsonb_build_object('version', 1, 'code', v_last ->> 'code', 'id', v_last ->> 'id'));
  end if;
  return jsonb_build_object('rows', v_rows, 'complete', true, 'next', null);
end;
$function$
