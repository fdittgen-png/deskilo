-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_board_reaches_item(p_workspace_id uuid, p_layout jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_sizes text[] := case p_layout ->> 'orientation'
    when 'tall' then array['phone', 'tablet_tall', 'tablet', 'desk']
    when 'wide' then array['phone_wide', 'phone', 'tablet', 'desk']
    else array['phone', 'tablet', 'desk'] end;
  v_first int;
begin
  select min(s.n) into v_first
    from unnest(v_sizes) with ordinality s(size, n)
   where exists (select 1 from jsonb_path_query(p_layout, '$.pages[*].grids') g
                  where jsonb_path_exists(g -> s.size, '$.cells[*] ? (@.kind == "item_key" || @.kind == "category_key")'));
  if v_first is null then
    return false;
  end if;
  return exists (
    select 1
      from jsonb_path_query(p_layout, '$.pages[*].grids') g
      cross join lateral (select g -> s.size as grid
                            from unnest(v_sizes) with ordinality s(size, n)
                           where jsonb_typeof(g -> s.size) = 'object'
                           order by (s.n - v_first + cardinality(v_sizes)) % cardinality(v_sizes)
                           limit 1) shown
      cross join lateral jsonb_path_query(shown.grid, '$.cells[*] ? (@.kind == "item_key").params.item_id') x
      join public.services i on i.id::text = x #>> '{}'
     where i.workspace_id = p_workspace_id and i.active and i.sellable and i.price_cents > 0
       and not public.item_has_variants(i.id));
end
$function$
