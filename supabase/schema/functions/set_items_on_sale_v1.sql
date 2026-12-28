-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_items_on_sale_v1(p_workspace_id uuid, p_request_id uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
