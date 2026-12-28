-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- 1488 -- a till with nothing to sell.
--
--   * A till board draws the published layout only while an item can be rung up on it: on a page's grid as the board
--     chooses it stands the key of an item that is active, on sale and kept without sizes or colours; a price of 0 is free of
--     charge and counts. A key that opens an empty page no longer hides the keys made from the items. The app keeps the
--     same rule (till_reach.dart).
--   * An item with sizes or colours is not handed to a board: a board has no way to ask which one is sold.
--   * One command puts items on sale at the till or takes them off it, all or none (set_items_on_sale_v1).
--   * till_layout_problems names a cell of an unknown kind also as the first call of a connection.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- Whether an item is kept in sizes or colours that are in use: the till cannot ask which one is sold.
create or replace function public.item_has_variants(p_item_id uuid) returns boolean
language sql stable security definer set search_path to '' as $fn$
  select exists (select 1 from public.item_variants v where v.item_id = p_item_id and v.active)
$fn$;
revoke execute on function public.item_has_variants(uuid) from public, anon, authenticated;

-- Whether an item can be rung up on [p_layout] as a till board draws it. The board takes the sizes in the order of
-- board_layout.c: it starts at the first size that has an item or category key on some page, and a page without that grid
-- shows the next one it has. Every page has its tab, so every page is reached.
create or replace function public.till_board_reaches_item(p_workspace_id uuid, p_layout jsonb) returns boolean
language plpgsql stable security definer set search_path to '' as $fn$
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
     where i.workspace_id = p_workspace_id and i.active and i.sellable
       and not public.item_has_variants(i.id));
end
$fn$;
revoke execute on function public.till_board_reaches_item(uuid, jsonb) from public, anon, authenticated;

-- restates 1096: whether the layout stands is asked of till_board_reaches_item, and an item with sizes is left out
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
$function$;

revoke execute on function public.counter_board_catalogue_v1(uuid, uuid, integer) from public, anon;

-- the select that found no kind has emptied the row already; setting it to null takes its columns away, and the first call
-- of a connection then fails where it reads one
do $do$
declare
  v text := pg_temp.anchor_replace(pg_get_functiondef('public.till_layout_problems(uuid, text, jsonb, integer)'::regprocedure), $old$          v_min := null;
$old$, '');
begin
  if v is null then raise exception 'till_layout_problems: its anchor is not there exactly once' using errcode = 'DK409'; end if;
  execute v;
end
$do$;

-- Puts items on sale at the till, or takes them off it: [p_items] names each changed item with the revision the person saw and
-- whether it is sold from now on. All of them or none, each through save_stock_item_v1, so that the right, the refusals and
-- the trace are those of one item saved. An item that is not sold and has no price is asked for its price first. The items
-- are taken in the order of their ids, so two people who save at the same time wait for each other and never block.
create or replace function public.set_items_on_sale_v1(p_workspace_id uuid, p_request_id uuid, p_items jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_result jsonb;
  v_item public.services;
  e record;
  v_saved jsonb := '[]'::jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_items), '') <> 'array' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if jsonb_array_length(p_items) not between 1 and 500
     or exists (select 1 from jsonb_array_elements(p_items) x
                 where jsonb_typeof(x) <> 'object'
                    or coalesce(x ->> 'item_id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                    or coalesce(x ->> 'revision', '') !~ '^[0-9]{1,9}$'
                    or coalesce(jsonb_typeof(x -> 'sellable'), '') <> 'boolean')
     or (select count(distinct x ->> 'item_id') from jsonb_array_elements(p_items) x) <> jsonb_array_length(p_items) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_items_on_sale|' || p_items::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_items_on_sale', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  for e in select (x ->> 'item_id')::uuid as item_id, (x ->> 'revision')::int as revision, (x ->> 'sellable')::boolean as sellable
             from jsonb_array_elements(p_items) x order by 1 loop
    select * into v_item from public.services where id = e.item_id and workspace_id = p_workspace_id for update;
    if e.sellable and v_item.id is not null and not v_item.sellable and v_item.price_cents = 0 then
      perform public.refuse('DKG33', jsonb_build_object('field', 'price_cents', 'reason', 'price_missing', 'item_id', v_item.id, 'item_name', v_item.name),
        'an item that is sold has a price');
    end if;
    -- the request of one item is made from this one and the item, so its record is found again and never collides
    v_saved := v_saved || jsonb_build_array(public.save_stock_item_v1(p_workspace_id, e.item_id, e.revision,
      md5(p_request_id::text || '|' || e.item_id::text)::uuid, jsonb_build_object('sellable', e.sellable)) - 'replayed');
  end loop;
  v_result := jsonb_build_object('items', v_saved, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'stock_items_on_sale', v_digest, v_result);
  return v_result;
end
$fn$;
revoke execute on function public.set_items_on_sale_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.set_items_on_sale_v1(uuid, uuid, jsonb) to authenticated;

select public.set_deskilo_schema_version(1488);
