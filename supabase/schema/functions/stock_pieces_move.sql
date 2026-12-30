-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_pieces_move(p_workspace_id uuid, p_item_id uuid, p_variant uuid, p_lot uuid, p_line jsonb, p_from uuid, p_to uuid, p_reason text, p_qty numeric)
 RETURNS uuid[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_mode text;
  v_units jsonb := p_line -> 'units';
  v_tracking text;
  v_n int;
  v_fk text;
  v_tk text;
  v_expect text;
  v_state text;
  u jsonb;
  v_code text;
  v_pid uuid;
  pc public.stock_tagged_units;
  v_ids uuid[] := array[]::uuid[];
  v_new uuid;
  v_ix int := 0;
  v_grace int := coalesce((public.setting_value(p_workspace_id, 'stock.tag_rebind_grace_days') #>> '{}')::int, 30);
begin
  if not public.feature_effective(p_workspace_id, 'stockTags') then
    if v_units is not null then
      perform public.stock_config_refuse('units', 'units_not_tracked');
    end if;
    return array[]::uuid[];
  end if;
  v_mode := public.item_effective_core(p_item_id) #>> '{parameters,tag_mode,value}';
  if v_mode is distinct from 'per_unit' then
    if v_units is not null then
      perform public.stock_config_refuse('units', 'units_not_tracked');
    end if;
    return array[]::uuid[];
  end if;
  select tracking into v_tracking from public.services where id = p_item_id;
  if v_tracking <> 'serial' then
    perform public.stock_config_refuse('tag_mode', 'needs_serial');
  end if;
  -- the mode is pinned on the item once pieces are named: a later change of its group, of the business default
  -- or of its own group assignment cannot turn the piece-by-piece rule off while pieces are in stock
  update public.services set tag_mode = 'per_unit', stock_revision = stock_revision + 1
   where id = p_item_id and tag_mode is distinct from 'per_unit';
  if v_units is null or jsonb_typeof(v_units) <> 'array' or jsonb_array_length(v_units) = 0 then
    raise exception 'name the pieces: this item is tracked piece by piece' using errcode = 'DKG25';
  end if;
  v_n := jsonb_array_length(v_units);
  if p_qty <> v_n then
    raise exception 'name the pieces: % named for a quantity of %', v_n, p_qty using errcode = 'DKG25';
  end if;
  select kind into v_fk from public.stock_locations where id = p_from;
  select kind into v_tk from public.stock_locations where id = p_to;
  v_expect := case v_fk when 'customer' then 'sold' when 'supplier' then 'returned' when 'loss' then 'written_off' else 'in_stock' end;
  v_state := case v_tk when 'customer' then 'sold' when 'supplier' then 'returned' when 'loss' then 'written_off' else 'in_stock' end;
  for u in select value from jsonb_array_elements(v_units) loop
    v_ix := v_ix + 1;
    v_code := public.stock_tag_normalize(u ->> 'tag');
    begin
      v_pid := nullif(u ->> 'piece_id', '')::uuid;
    exception when others then
      perform public.stock_config_refuse('units', 'malformed');
    end;
    if v_pid is null and v_code is not null then
      select t.piece_id into v_pid from public.stock_tags t
       where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'active' and t.owner_kind = 'piece';
    end if;
    if v_pid is not null then
      select * into pc from public.stock_tagged_units where id = v_pid and workspace_id = p_workspace_id for update;
      if pc.id is null or pc.item_id <> p_item_id or pc.variant_id is distinct from p_variant or pc.lot_id is distinct from p_lot
         or pc.location_id <> p_from or pc.state <> v_expect or v_pid = any (v_ids) then
        raise exception 'a named piece is not where this movement takes it from' using errcode = 'DKG26',
          detail = jsonb_build_object('unit', v_ix, 'piece_id', pc.id, 'state', pc.state, 'place_id', pc.location_id,
                                      'place', (select z.code from public.stock_locations z where z.id = pc.location_id))::text;
      end if;
      update public.stock_tagged_units set location_id = p_to, state = v_state where id = pc.id;
      v_ids := v_ids || pc.id;
    else
      -- a piece from outside: made at the place it arrives at, with an unbound tag
      if v_code is null or v_fk not in ('supplier', 'opening', 'loss')
         or p_reason in ('return_out', 'return_in', 'correction') then
        raise exception 'a named piece is not where this movement takes it from' using errcode = 'DKG26',
          detail = jsonb_build_object('unit', v_ix)::text;
      end if;
      -- the same lock a bind and a retire take on the code, so a receipt and a bind of one code serialise
      perform pg_advisory_xact_lock(hashtextextended('stock_tag:' || p_workspace_id::text || ':' || v_code, 0));
      if exists (select 1 from public.stock_tags t where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'active') then
        raise exception 'tag % is already on %', v_code,
          public.stock_tag_owner_text((select t from public.stock_tags t where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'active'))
          using errcode = 'DKG22', detail = jsonb_build_object('unit', v_ix)::text;
      end if;
      if exists (select 1 from public.stock_tags t where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'retired'
                  and t.retired_at > public.business_now(p_workspace_id) - make_interval(days => v_grace)) then
        raise exception 'tag % was retired lately and may be bound again after % days', v_code, v_grace using errcode = 'DKG23', detail = jsonb_build_object('unit', v_ix, 'code', v_code, 'days', v_grace)::text;
      end if;
      insert into public.stock_tagged_units (workspace_id, item_id, variant_id, lot_id, location_id, state)
      values (p_workspace_id, p_item_id, p_variant, p_lot, p_to, v_state) returning id into v_new;
      insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, item_id, piece_id)
      values (p_workspace_id, v_code, public.stock_tag_kind(v_code), 'piece', p_item_id, v_new);
      v_ids := v_ids || v_new;
    end if;
  end loop;
  return v_ids;
end;
$function$
