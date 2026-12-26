-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (new keys in what an item is made from and in answers; an app of the last release sends a price with every item, 0 where the field was
--  empty, and goes on as before)
--
-- An item without a price is never sold for nothing.
--
--   * create_stock_item_v1 takes sellable and purchasable, both on when they are left out, and refuses an item that is sold without a
--     price (DKG33). An item that is not sold is kept with the price 0, whatever is sent with it.
--   * A line of a file without a price comes in as not for sale, also when it is brought again; 0 in the file is free of charge.
--     The answer about a file of items says how many such lines there are and names the first three (not_for_sale).
--   * add_counterpart_item_v1 makes its item as not for sale in one step: it has no price of its own.
--   * A code that is in use is refused with the item that has it (item_id and item_name). Whoever hears it manages the stock of this
--     business and so may read its items; a code of another business is not asked at all.
--   * purchasable was off for goods only because nobody was asked. It is switched on for what a purchase order, a supplier's bill or a
--     supplier's article number shows to be bought; the rest is left as it is.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── a new item ──────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0955: 14 of 84 lines change
create or replace function public.create_stock_item_v1(p_workspace_id uuid, p_request_id uuid, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowed constant text[] := array['name', 'price_cents', 'vat_rate_id', 'inventory_unit', 'barcode', 'home_location_id',
                                     'sellable', 'purchasable'];
  v_key text;
  v_name text;
  v_unit text;
  v_barcode text;
  v_home uuid;
  v_digest text;
  v_done jsonb;
  v_item uuid;
  v_saved jsonb;
  v_sold boolean;
  v_bought boolean;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', null, 'not allowed to create an item');
  perform public.command_actor(p_workspace_id, 'manageStock', null, 'not allowed to create an item');
  if p_request_id is null or coalesce(jsonb_typeof(p_item), '') <> 'object' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  for v_key in select jsonb_object_keys(p_item) loop
    if not (v_key = any (v_allowed)) then
      perform public.stock_config_refuse(v_key, 'malformed');
    end if;
  end loop;
  v_name := btrim(coalesce(p_item ->> 'name', ''));
  v_unit := nullif(btrim(coalesce(p_item ->> 'inventory_unit', '')), '');
  if v_unit is null then
    perform public.stock_config_refuse('inventory_unit', 'unit_unknown');
  end if;
  v_barcode := nullif(btrim(coalesce(p_item ->> 'barcode', '')), '');
  v_home := public.stock_config_uuid(p_item, 'home_location_id', 'home_location_id');
  v_sold := public.stock_config_bool(p_item, 'sellable', 'sellable', true);
  v_bought := public.stock_config_bool(p_item, 'purchasable', 'purchasable', true);
  -- nothing typed is a question, a typed 0 is a price: only what is sold has one
  if v_sold and nullif(btrim(coalesce(p_item ->> 'price_cents', '')), '') is null then
    perform public.refuse('DKG33', '{"field": "price_cents", "reason": "price_missing"}'::jsonb,
      'an item that is sold needs a price, and 0 when it is free of charge');
  end if;

  v_digest := md5('stock_item_create|' || p_item::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_item_create', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;

  -- 1. the service, by the command that owns it
  v_item := (public.create_service_v1(
    p_workspace_id,
    md5(p_request_id::text || ':service')::uuid,
    jsonb_strip_nulls(jsonb_build_object(
      'name', v_name,
      'price_cents', case when v_sold then (p_item ->> 'price_cents')::int else 0 end,
      'vat_rate_id', nullif(p_item ->> 'vat_rate_id', '')))
  ) ->> 'id')::uuid;

  -- 2. its stock settings: kept in stock, bought and sold as said, in its unit, with its barcode
  v_saved := public.save_stock_item_v1(
    p_workspace_id,
    v_item,
    (select s.stock_revision from public.services s where s.id = v_item),
    md5(p_request_id::text || ':settings')::uuid,
    jsonb_build_object(
      'stockable', true, 'purchasable', v_bought, 'sellable', v_sold,
      'inventory_unit', v_unit, 'tracking', 'none', 'shelf_life_days', null,
      'units', '[]'::jsonb,
      'codes', case when v_barcode is null then '[]'::jsonb
                    else jsonb_build_array(jsonb_build_object('code', v_barcode, 'kind', 'own')) end));

  -- 3. its home place, when one is chosen
  if v_home is not null then
    perform public.set_stock_home_v1(p_workspace_id, v_item, null, v_home, md5(p_request_id::text || ':home')::uuid);
  end if;

  return public.request_finish(p_workspace_id, p_request_id, 'stock_item_create', v_digest,
    jsonb_build_object('item_id', v_item, 'revision', (v_saved ->> 'revision')::int, 'replayed', false));
end;
$function$;

revoke execute on function public.create_stock_item_v1(uuid, uuid, jsonb) from public, anon;

-- ── a code in use names its item ────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure),
    $o$    if v_code = any (v_codes_seen)
       or exists (select 1 from public.item_codes c
                   where c.workspace_id = p_workspace_id and c.code = v_code and c.item_id <> p_item_id) then$o$,
    $n$    perform public.refuse('DKG11', jsonb_build_object('field', format('codes[%s].code', i - 1), 'reason', 'code_duplicate',
                                                      'item_id', s.id, 'item_name', s.name), 'another item has this code')
       from public.item_codes c join public.services s on s.id = c.item_id
      where c.workspace_id = p_workspace_id and c.code = v_code and c.item_id <> p_item_id;
    if v_code = any (v_codes_seen) then$n$);
  if v_def is null then
    raise exception '1414: the save_stock_item_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── an item made from the line of a linked business ─────────────────────────────────────────────────────────
-- it has no price of its own yet, so it is made as not for sale at once; before, it was made and then taken off sale
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.add_counterpart_item_v1(uuid, uuid, integer, uuid, uuid)'::regprocedure),
    $o$      jsonb_build_object('name', v_text, 'inventory_unit', case when v_known and v_unit is not null then v_unit else 'piece' end));
    v_item := (v_made ->> 'item_id')::uuid;
    perform public.save_stock_item_v1(p_workspace_id, v_item, (v_made ->> 'revision')::int, md5(p_request_id::text || ':offer')::uuid, '{"sellable": false}');$o$,
    $n$      jsonb_build_object('name', v_text, 'inventory_unit', case when v_known and v_unit is not null then v_unit else 'piece' end, 'sellable', false));
    v_item := (v_made ->> 'item_id')::uuid;$n$);
  if v_def is null then
    raise exception '1414: the add_counterpart_item_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── what a file brings ──────────────────────────────────────────────────────────────────────────────────────
create or replace function public.take_on_write_item(p_row take_on_rows)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(p_row.workspace_id);
  v_price numeric := public.take_on_decimal(d ->> 'price', 'price', v_digits);
begin
  return (public.create_stock_item_v1(p_row.workspace_id, public.take_on_request(p_row), jsonb_strip_nulls(jsonb_build_object(
    'name', d ->> 'name',
    'inventory_unit', d ->> 'unit',
    'price_cents', (v_price * 10::numeric ^ v_digits)::bigint,
    'sellable', v_price is not null,
    'vat_rate_id', public.take_on_vat_rate(p_row.workspace_id, d ->> 'vat_rate'),
    'barcode', d ->> 'barcode',
    'home_location_id', public.take_on_place(p_row.workspace_id, d ->> 'home_place', 'home_place')))) ->> 'item_id')::uuid;
end;
$function$;

create or replace function public.take_on_bring_item(p_row take_on_rows, p_item uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w constant uuid := p_row.workspace_id;
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(w);
  v_unit text := btrim(coalesce(d ->> 'unit', ''));
  v_code text := btrim(coalesce(d ->> 'barcode', ''));
  v_home uuid := public.take_on_place(w, d ->> 'home_place', 'home_place');
  v_price numeric := public.take_on_decimal(d ->> 'price', 'price', v_digits);
  s public.services;
begin
  update public.services
     set name = btrim(coalesce(d ->> 'name', '')), active = true,
         price_cents = coalesce(v_price * 10::numeric ^ v_digits, 0)::int,
         vat_rate_id = public.take_on_vat_rate(w, d ->> 'vat_rate')
   where id = p_item and workspace_id = w returning * into s;
  perform public.save_stock_item_v1(w, p_item, s.stock_revision, public.take_on_request(p_row, 'settings'),
    jsonb_build_object('stockable', true, 'purchasable', true, 'sellable', v_price is not null, 'inventory_unit', v_unit,
      'codes', case when v_code = '' then '[]'::jsonb else jsonb_build_array(jsonb_build_object('code', v_code, 'kind', 'own')) end)
    -- the units somebody added are counted in the old one, so they go with it
    || case when v_unit is distinct from s.inventory_unit then '{"units": []}'::jsonb else '{}'::jsonb end);
  perform public.set_stock_home_v1(w, p_item, null, v_home, public.take_on_request(p_row, 'home'));
  return p_item;
end;
$function$;

create or replace function public.take_on_answer(p_batch uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.take_on_batches b set counts = c.counts
    from (select jsonb_build_object('rows', count(*), 'accepted', count(*) filter (where r.verdict = 'accepted'),
                   'refused', count(*) filter (where r.verdict = 'refused'),
                   'known', count(*) filter (where r.verdict = 'known')) counts,
                 count(*) filter (where r.verdict is null) unchecked,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is null) unwritten,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is not null) written
            from public.take_on_rows r where r.batch_id = p_batch) c
   where b.id = p_batch
  returning jsonb_build_object('batch_id', b.id, 'kind', b.kind, 'file_name', b.file_name, 'state', b.state,
                               'counts', b.counts, 'left', c.unchecked, 'to_write', c.unwritten, 'written', c.written)
    -- items without a price come in as not for sale: how many, and the first three by name
    || case when b.kind <> 'items' then '{}'::jsonb else
         (select jsonb_build_object('not_for_sale', jsonb_build_object('count', count(*),
                   'names', coalesce(jsonb_agg(x.name order by x.line) filter (where x.n <= 3), '[]'::jsonb)))
            from (select btrim(coalesce(r.data ->> 'name', '')) name, r.line, row_number() over (order by r.line) n
                    from public.take_on_rows r
                   where r.batch_id = b.id and r.verdict = 'accepted' and r.data is not null
                     and btrim(coalesce(r.data ->> 'price', '')) = '') x) end;
$function$;

revoke execute on function public.take_on_write_item(public.take_on_rows) from public, anon;
revoke execute on function public.take_on_bring_item(public.take_on_rows, uuid) from public, anon;
revoke execute on function public.take_on_answer(uuid) from public, anon;

-- ── what is bought today ────────────────────────────────────────────────────────────────────────────────────
do $step$
declare
  v_items int;
  v_businesses int;
begin
  with bought as (
    update public.services s set purchasable = true, stock_revision = s.stock_revision + 1
     where s.stockable and not s.purchasable
       and (exists (select 1 from public.purchase_order_lines l where l.service_id = s.id)
         or exists (select 1 from public.purchase_lines l where l.service_id = s.id)
         or exists (select 1 from public.supplier_item_mappings m where m.item_id = s.id and btrim(coalesce(m.article_ref, '')) <> ''))
    returning s.workspace_id)
  select count(*), count(distinct workspace_id) into v_items, v_businesses from bought;
  raise notice '1414: % items of % businesses are bought from now on, of % businesses in all',
    v_items, v_businesses, (select count(*) from public.workspaces);
end
$step$;

select public.set_deskilo_schema_version(1414);
