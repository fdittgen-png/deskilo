-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_catalogue_v1(p_workspace_id uuid, p_till_id uuid, p_max integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_layout jsonb;
  v_ids uuid[];
  v_max int := least(32, greatest(1, coalesce(p_max, 8)));
begin
  perform public.command_actor(p_workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if p_till_id is null or not exists (select 1 from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id) then
    perform public.refuse('DKL02', '{"reason": "till"}'::jsonb, 'a board sells on the till of its lease');
  end if;
  select l.layout into v_layout from public.till_layouts l
   where l.till_id = p_till_id and l.status = 'published'
     and public.feature_effective(p_workspace_id, 'counterTillLayout');
  -- a layout on which no item can be rung up is no layout for the board: the keys made from the items stand
  if v_layout is not null and not public.till_board_reaches_item(p_workspace_id, v_layout) then
    v_layout := null;
  end if;
  if v_layout is not null then
    v_ids := array(select distinct (x #>> '{}')::uuid
                     from jsonb_path_query(v_layout, '$.pages[*].grids.*.cells[*] ? (@.kind == "item_key").params.item_id') x
                    where (x #>> '{}') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
  end if;
  return jsonb_build_object(
    'layout', v_layout,
    'items', coalesce((
      select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'price_cents',
                                coalesce((select public.item_promo_price(x) from public.services x where x.id = s.id), s.price_cents)) order by s.sort_order nulls last, s.name, s.id)
        from (select s.* from public.services s
               where s.workspace_id = p_workspace_id and s.active and s.sellable
                 and not public.item_has_variants(s.id)
                 and (v_ids is null or s.id = any (v_ids))
               order by s.sort_order nulls last, s.name, s.id
               limit case when v_ids is null then v_max else 64 end) s), '[]'::jsonb));
end;
$function$
