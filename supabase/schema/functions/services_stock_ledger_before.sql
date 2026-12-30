-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_stock_ledger_before()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_diff numeric;
  v_main uuid;
  v_loss uuid;
  v_req uuid := gen_random_uuid();
  v_part int := 0;
  v_actor uuid;
  t record;
begin
  if new.stock is not null then new.stockable := true; end if;
  if tg_op = 'INSERT' then
    if coalesce(new.stock, 0) <> 0 and public.stock_initialized(new.workspace_id)
       and not public.feature_effective(new.workspace_id, 'stockManagement')
       and coalesce(current_setting('deskilo.stock_count_edit', true), '') <> 'on' then
      raise exception 'the stock of this business is kept by its ledger: a new item has no count to write'
        using errcode = 'DKG13';
    end if;
    return new;
  end if;
  if (new.inventory_unit is distinct from old.inventory_unit or new.tracking is distinct from old.tracking)
     and exists (select 1 from public.stock_movements m where m.item_id = new.id) then
    raise exception 'this item has stock movements: its unit and tracking stay as they were written'
      using errcode = 'DKG08';
  end if;
  if new.stock is not distinct from old.stock
     or coalesce(current_setting('deskilo.stock_count_edit', true), '') = 'on' then
    return new;
  end if;
  -- the ledger keeps the stock: a count written from outside it is refused,
  -- whether the feature is on (use a stock command) or off (the history is kept)
  if public.stock_initialized(new.workspace_id) then
    -- the right is asked before the lifecycle: a person who may not move stock hears that
    perform public.stock_count_actor(new.workspace_id);
    raise exception 'the stock of this business is kept by its ledger: use a stock command, not the count'
      using errcode = 'DKG13';
  end if;
  if not public.feature_effective(new.workspace_id, 'stockManagement') then
    return new;
  end if;
  if exists (select 1 from public.item_variants x where x.item_id = new.id and x.active) then
    raise exception 'this item has variants: its count is kept per variant' using errcode = 'DKG12';
  end if;
  v_actor := public.stock_count_actor(new.workspace_id);
  v_diff := coalesce(new.stock, 0) - coalesce(old.stock, 0);
  v_main := public.stock_place(new.workspace_id, 'warehouse');
  v_loss := public.stock_place(new.workspace_id, 'loss');
  perform set_config('deskilo.stock_count_edit', 'on', true);
  if v_diff <> 0 then
    perform public.stock_apply_lines(new.workspace_id, v_actor, v_req, jsonb_build_array(jsonb_build_object(
        'item_id', new.id, 'from', case when v_diff > 0 then v_loss else v_main end, 'to', case when v_diff > 0 then v_main else v_loss end,
        'quantity', abs(v_diff)::text, 'expired_ack', true)), 'adjustment', public.business_now(new.workspace_id), '{}'::jsonb, 'legacy');
  end if;
  perform set_config('deskilo.stock_count_edit', '', true);
  return new;
end;
$function$
