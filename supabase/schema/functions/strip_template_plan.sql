-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.strip_template_plan(p_tree jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_l jsonb; v_o jsonb; v_d jsonb;
  v_offices jsonb; v_desks jsonb;
begin
  if p_tree is null or jsonb_typeof(p_tree) <> 'array' then
    return '[]'::jsonb;
  end if;
  for v_l in select value from jsonb_array_elements(p_tree) loop
    v_offices := '[]'::jsonb;
    for v_o in select value
                 from jsonb_array_elements(coalesce(v_l->'offices', '[]'::jsonb)) loop
      v_desks := '[]'::jsonb;
      for v_d in select value
                   from jsonb_array_elements(coalesce(v_o->'desks', '[]'::jsonb)) loop
        v_desks := v_desks || jsonb_build_array(v_d - 'price_cents');
      end loop;
      v_offices := v_offices || jsonb_build_array(
        (v_o - 'desks' - 'price_cents') || jsonb_build_object('desks', v_desks));
    end loop;
    v_out := v_out || jsonb_build_array(
      (v_l - 'offices' - 'images' - 'site' - 'background_path' - 'price_cents')
      || jsonb_build_object(
           'background_path', '',
           'images', '[]'::jsonb,
           'offices', v_offices));
  end loop;
  return v_out;
end $function$
