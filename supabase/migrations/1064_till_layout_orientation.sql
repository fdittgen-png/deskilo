-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (till_layout_problems restated from 0959 to check two more grid sizes; nothing stored changes)
--
-- #4600 -- till layouts in both orientations: a page may carry, beside its phone (tall), tablet and desk (wide) grids, a phone
-- grid turned wide (`phone_wide`) and a tablet grid turned tall (`tablet_tall`). Both are optional: a till whose window
-- is turned uses one when the page has it and its usual grid otherwise, so a layout without them reads as before. The
-- server now checks them like the other sizes (bounds, cells inside the grid, no overlap, known kinds, functions and
-- items) instead of keeping them unchecked as sizes it does not know.

-- restates 0959: 2 of 100 lines change
-- the rules a layout must meet, the same as the app's validateTillLayout, now for the turned grids too
CREATE OR REPLACE FUNCTION public.till_layout_problems(p_workspace_id uuid, p_name text, p_layout jsonb, p_max_cells integer)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out text[] := '{}';
  v_pages jsonb := coalesce(p_layout -> 'pages', '[]'::jsonb);
  v_page jsonb;
  v_size text;
  v_grid jsonb;
  v_cells jsonb;
  v_cell jsonb;
  v_other jsonb;
  v_cols integer;
  v_rows integer;
  v_p integer := 0;
  v_i integer;
  v_j integer;
  v_count integer := 0;
  v_c integer; v_r integer; v_cs integer; v_rs integer;
  v_min record;
  v_side integer := public.till_layout_max_grid_side();
  v_item text;
begin
  -- bounded before any walk: a layout past the byte cap or the cell cap is refused without looking at its cells, so a
  -- huge layout never costs the quadratic overlap check
  if octet_length(p_layout::text) > public.till_layout_max_bytes() then
    return array['too_large'];
  end if;
  if p_name is null or btrim(p_name) = '' then v_out := array_append(v_out, 'no_name'); end if;
  if jsonb_typeof(v_pages) <> 'array' or jsonb_array_length(v_pages) = 0 then
    return array_append(v_out, 'no_pages');
  end if;
  for v_page in select value from jsonb_array_elements(v_pages) loop
    for v_size, v_grid in select key, value from jsonb_each(coalesce(v_page -> 'grids', '{}'::jsonb)) loop
      -- every size counts, the ones this server does not know included
      v_count := v_count + case when jsonb_typeof(v_grid -> 'cells') = 'array' then jsonb_array_length(v_grid -> 'cells') else 0 end;
    end loop;
  end loop;
  if v_count > p_max_cells then return array_append(v_out, 'too_large'); end if;
  for v_page in select value from jsonb_array_elements(v_pages) loop
    if jsonb_typeof(v_page -> 'grids') is distinct from 'object' or v_page -> 'grids' = '{}'::jsonb then
      v_out := array_append(v_out, format('no_grid page %s', v_p));
    end if;
    for v_size, v_grid in select key, value from jsonb_each(coalesce(v_page -> 'grids', '{}'::jsonb)) loop
      -- a size this server does not know is kept, not drawn; phone_wide and tablet_tall are the turned grids (1064)
      if v_size not in ('phone', 'tablet', 'desk', 'phone_wide', 'tablet_tall') then continue; end if;
      v_cols := (v_grid ->> 'cols')::integer;
      v_rows := (v_grid ->> 'rows')::integer;
      if v_cols is null or v_rows is null or v_cols < 1 or v_rows < 1 or v_cols > v_side or v_rows > v_side then
        v_out := array_append(v_out, format('bad_grid page %s %s', v_p, v_size));
        continue;
      end if;
      v_cells := case when jsonb_typeof(v_grid -> 'cells') = 'array' then v_grid -> 'cells' else '[]'::jsonb end;
      for v_i in 0 .. jsonb_array_length(v_cells) - 1 loop
        v_cell := v_cells -> v_i;
        v_c := coalesce((v_cell ->> 'col')::integer, 0);
        v_r := coalesce((v_cell ->> 'row')::integer, 0);
        v_cs := coalesce((v_cell ->> 'col_span')::integer, 1);
        v_rs := coalesce((v_cell ->> 'row_span')::integer, 1);
        select * into v_min from public.till_layout_kinds() k where k.kind = v_cell ->> 'kind';
        if not found then
          v_out := array_append(v_out, format('unknown_kind page %s %s cell %s', v_p, v_size, v_i));
          v_min := null;
        end if;
        if v_c < 0 or v_r < 0 or v_cs < 1 or v_rs < 1 or v_c + v_cs > v_cols or v_r + v_rs > v_rows then
          v_out := array_append(v_out, format('outside_grid page %s %s cell %s', v_p, v_size, v_i));
        elsif v_min is not null and (v_cs < v_min.min_cols or v_rs < v_min.min_rows) then
          v_out := array_append(v_out, format('too_small page %s %s cell %s', v_p, v_size, v_i));
        end if;
        for v_j in 0 .. v_i - 1 loop
          v_other := v_cells -> v_j;
          if v_c < coalesce((v_other ->> 'col')::integer, 0) + coalesce((v_other ->> 'col_span')::integer, 1)
             and coalesce((v_other ->> 'col')::integer, 0) < v_c + v_cs
             and v_r < coalesce((v_other ->> 'row')::integer, 0) + coalesce((v_other ->> 'row_span')::integer, 1)
             and coalesce((v_other ->> 'row')::integer, 0) < v_r + v_rs then
            v_out := array_append(v_out, format('overlap page %s %s cell %s', v_p, v_size, v_i));
          end if;
        end loop;
        if v_cell ->> 'kind' = 'function_key'
           and coalesce(v_cell #>> '{params,function}', '') not in (select f from public.till_layout_functions() f) then
          v_out := array_append(v_out, format('unknown_function page %s %s cell %s', v_p, v_size, v_i));
        end if;
        if v_cell ->> 'kind' = 'item_key' then
          v_item := v_cell #>> '{params,item_id}';
          if v_item is null or v_item !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
             or not exists (select 1 from public.services s where s.id = v_item::uuid and s.workspace_id = p_workspace_id) then
            v_out := array_append(v_out, format('unknown_item page %s %s cell %s', v_p, v_size, v_i));
          end if;
        end if;
      end loop;
    end loop;
    v_p := v_p + 1;
  end loop;
  return v_out;
end
$function$;

revoke execute on function public.till_layout_problems(uuid, text, jsonb, integer) from public, anon, authenticated;

select public.set_deskilo_schema_version(1064);
