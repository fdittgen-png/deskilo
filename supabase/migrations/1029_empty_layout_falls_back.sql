-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (counter_board_catalogue_v1 restated whole from its live definition, 1004; nothing stored changes)
--
-- #4543 -- a published till layout with nothing to sell (no item key and no category key) falls back to the generated
-- keys on the till board, as the app's till does: the catalogue answers no layout and the business's first sellable
-- items, as for a till without a layout. A layout with keys answers as before: its layout and the items its keys name.

-- restates 1004
create or replace function public.counter_board_catalogue_v1(p_workspace_id uuid, p_till_id uuid, p_max int)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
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
  -- a layout with nothing to sell is no layout for the board: the generated keys stand
  if v_layout is not null
     and not jsonb_path_exists(v_layout, '$.pages[*].grids.*.cells[*] ? (@.kind == "item_key" || @.kind == "category_key")') then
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
      select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'price_cents', s.price_cents) order by s.sort_order nulls last, s.name, s.id)
        from (select s.* from public.services s
               where s.workspace_id = p_workspace_id and s.active and s.sellable
                 and (v_ids is null or s.id = any (v_ids))
               order by s.sort_order nulls last, s.name, s.id
               limit case when v_ids is null then v_max else 64 end) s), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.counter_board_catalogue_v1(uuid, uuid, int) from public, anon;
grant execute on function public.counter_board_catalogue_v1(uuid, uuid, int) to authenticated;

select public.set_deskilo_schema_version(1029);
