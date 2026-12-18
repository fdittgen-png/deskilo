-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one internal helper new, request_stored; purchase_request_begin, request_begin, stock_command_outcome_v1,
-- save_supplier_item_mapping_v1, save_stock_location_v1 and save_stock_item_v1 restated; save_item_variants_v1,
-- save_item_dimension_v1, save_stock_reorder_point_v1, set_stock_home_v1 and stock_move_v1 patched at asserted
-- anchors; no table, column, parameter or grant changes)
--
-- #4454 -- a request id is answered only to its sender, in the stock commands too. The stock commands that kept their
-- answer in the request store themselves (the item, place, variant, dimension, reorder point, supplier article and
-- home place saves, and the generic move) now keep it through the store's helpers, request_begin and request_finish,
-- like the other stock commands. The store is read in one place, request_stored, which both helpers and the outcome
-- reader call:
--   * a request id sent again by the person who sent it first gets the kept answer, as before (a save says
--     `replayed`);
--   * the same id sent by another person is refused (DKG31, reason `request_owner`) and gets no answer, not even
--     whether the request differs;
--   * the same id with other values is refused as before (DKG07 in these commands, DKG30 in purchase_request_begin);
--   * a call with no person signed in (the service role or a database job) is the server's own and is answered as
--     before.
-- stock_command_outcome_v1 (what a transfer, a consumption or a loss answered, read again) reads through the same
-- helper: another person's request is refused (DKG31) instead of read as no outcome.
-- Who may: unchanged. Refusals: DKG31 `request_owner` added to these commands; every other code and sentence unchanged.
-- An app of the last release: a save or move it repeats is answered as before; a request id of another person (never
-- sent by the app, which makes a new id per intent) is refused with words it already has (DKG31).


-- the kept request and its sender, in one place: a person other than the one who sent the request is refused before
-- anything of it is read; a call with nobody signed in is the server's own and reads it
create or replace function public.request_stored(p_workspace_id uuid, p_request_id uuid)
returns public.purchase_requests language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.purchase_requests;
begin
  select * into v from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v.id is not null and auth.uid() is not null and v.created_by_user is distinct from auth.uid() then
    perform public.refuse('DKG31', '{"reason": "request_owner"}'::jsonb, 'this request id was sent by someone else');
  end if;
  return v;
end;
$fn$;
revoke execute on function public.request_stored(uuid, uuid) from public, anon, authenticated;


-- restates 1192
create or replace function public.purchase_request_begin(
  p_workspace_id uuid,
  p_request_id uuid,
  p_operation text,
  p_digest text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v public.purchase_requests;
begin
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  -- the sender first (request_stored): another person learns nothing of the request, not even whether it differs
  v := public.request_stored(p_workspace_id, p_request_id);
  if v.id is null then return null; end if;
  if v.operation <> p_operation or v.digest <> p_digest then
    perform public.refuse('DKG30', '{"reason": "request_changed"}'::jsonb, 'this request id was already used for a different request');
  end if;
  return v.result;
end;
$fn$;
revoke execute on function public.purchase_request_begin(uuid, uuid, text, text) from public, anon, authenticated;

-- restates 1192
create or replace function public.request_begin(
  p_workspace_id uuid,
  p_request_id uuid,
  p_operation text,
  p_digest text
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done public.purchase_requests;
begin
  if p_workspace_id is null or p_request_id is null or coalesce(p_operation, '') = '' or coalesce(p_digest, '') = '' then
    raise exception 'a command names its business, its request id, its operation and its digest' using errcode = 'DKG07';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  -- the sender first (request_stored): another person learns nothing of the request, not even whether it differs
  v_done := public.request_stored(p_workspace_id, p_request_id);
  if v_done.id is null then
    return null;
  end if;
  if v_done.operation <> p_operation or v_done.digest <> p_digest then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
  end if;
  return v_done.result;
end;
$fn$;
revoke execute on function public.request_begin(uuid, uuid, text, text) from public, anon, authenticated;

-- the outcome of an earlier stock command, read again: the same rule
-- restates 0847
create or replace function public.stock_command_outcome_v1(
  p_workspace_id uuid,
  p_request_id uuid
) returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.purchase_requests;
begin
  perform public.stock_ops_actor(p_workspace_id);
  -- only the caller's own request (another person's is refused by request_stored), and only the stock commands of
  -- this family
  v := public.request_stored(p_workspace_id, p_request_id);
  if v.id is null
     or v.operation not in ('stock_transfer', 'stock_transfer_load', 'stock_transfer_receive', 'stock_consumption', 'stock_loss') then
    return null;
  end if;
  -- the feature and right the command itself asks for
  if v.operation in ('stock_consumption', 'stock_loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
    raise exception 'taking goods out is off in this business' using errcode = 'DKG01';
  end if;
  return jsonb_build_object('operation', v.operation, 'result', v.result);
end;
$fn$;
revoke execute on function public.stock_command_outcome_v1(uuid, uuid) from public, anon;
grant execute on function public.stock_command_outcome_v1(uuid, uuid) to authenticated;

-- the stock commands keep their answer through the helpers: patched at asserted anchors where few patches came before
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_item_variants_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.purchase_requests;
$o$,
    $n$  v_done jsonb;
$n$);
  if v_def is null then raise exception 'save_item_variants_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'item_variants_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
$o$,
    $n$  v_done := public.request_begin(p_workspace_id, p_request_id, 'item_variants_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
$n$);
  if v_def is null then raise exception 'save_item_variants_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'item_variants_save', v_digest, v_result);
$o$,
    $n$  perform public.request_finish(p_workspace_id, p_request_id, 'item_variants_save', v_digest, v_result);
$n$);
  if v_def is null then raise exception 'save_item_variants_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_item_dimension_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.purchase_requests;
$o$,
    $n$  v_done jsonb;
$n$);
  if v_def is null then raise exception 'save_item_dimension_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'item_dimension_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
$o$,
    $n$  v_done := public.request_begin(p_workspace_id, p_request_id, 'item_dimension_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
$n$);
  if v_def is null then raise exception 'save_item_dimension_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'item_dimension_save', v_digest, v_result);
$o$,
    $n$  perform public.request_finish(p_workspace_id, p_request_id, 'item_dimension_save', v_digest, v_result);
$n$);
  if v_def is null then raise exception 'save_item_dimension_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_stock_reorder_point_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.purchase_requests;
$o$,
    $n$  v_done jsonb;
$n$);
  if v_def is null then raise exception 'save_stock_reorder_point_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_reorder_point_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
$o$,
    $n$  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_reorder_point_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
$n$);
  if v_def is null then raise exception 'save_stock_reorder_point_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_reorder_point_save', v_digest, v_result);
$o$,
    $n$  perform public.request_finish(p_workspace_id, p_request_id, 'stock_reorder_point_save', v_digest, v_result);
$n$);
  if v_def is null then raise exception 'save_stock_reorder_point_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.set_stock_home_v1(uuid, uuid, uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.purchase_requests;
$o$,
    $n$  v_done jsonb;
$n$);
  if v_def is null then raise exception 'set_stock_home_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_home_set' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
$o$,
    $n$  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_home_set', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
$n$);
  if v_def is null then raise exception 'set_stock_home_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_home_set', v_digest, v_result);
$o$,
    $n$  perform public.request_finish(p_workspace_id, p_request_id, 'stock_home_set', v_digest, v_result);
$n$);
  if v_def is null then raise exception 'set_stock_home_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.stock_move_v1(uuid, uuid, jsonb, text, timestamptz, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.purchase_requests;
$o$,
    $n$  v_done jsonb;
$n$);
  if v_def is null then raise exception 'stock_move_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done := null;
  perform pg_advisory_xact_lock(hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_move' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result;
  end if;
$o$,
    $n$  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_move', v_digest);
  if v_done is not null then
    return v_done;
  end if;
$n$);
  if v_def is null then raise exception 'stock_move_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_move', v_digest,
          jsonb_build_object('request_id', p_request_id, 'movements', v_out))
  returning result into v_out;
$o$,
    $n$  v_out := public.request_finish(p_workspace_id, p_request_id, 'stock_move', v_digest,
                                 jsonb_build_object('request_id', p_request_id, 'movements', v_out));
$n$);
  if v_def is null then raise exception 'stock_move_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- restated whole where the patches since their last whole definition reach the ceiling (from their snapshots)

-- restates 0837: 5 of 118 lines change
create or replace function public.save_supplier_item_mapping_v1(
  p_workspace_id uuid,
  p_mapping_id uuid,
  p_expected_revision integer,
  p_request_id uuid,
  p_mapping jsonb
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_old public.supplier_item_mappings;
  v_supplier uuid;
  v_item uuid;
  v_variant uuid;
  v_ref text;
  v_unit text;
  v_active boolean;
  v_pref boolean;
  v_desc text;
  v_price bigint;
  v_currency text;
  v_min numeric;
  v_multiple numeric;
  v_lead bigint;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_mapping), '') <> 'object'
     or (p_mapping_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('supplier_item_mapping_save|' || coalesce(p_mapping_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_mapping::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_item_mapping_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_mapping_id is not null then
    select * into v_old from public.supplier_item_mappings
     where id = p_mapping_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a mapping of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this mapping changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_supplier := coalesce(nullif(p_mapping ->> 'supplier_id', '')::uuid, v_old.supplier_id);
  v_item := coalesce(nullif(p_mapping ->> 'item_id', '')::uuid, v_old.item_id);
  v_variant := case when p_mapping ? 'variant_id' then nullif(p_mapping ->> 'variant_id', '')::uuid else v_old.variant_id end;
  v_ref := btrim(coalesce(p_mapping ->> 'article_ref', v_old.article_ref, ''));
  v_unit := case when p_mapping ? 'purchase_unit' then nullif(btrim(coalesce(p_mapping ->> 'purchase_unit', '')), '') else v_old.purchase_unit end;
  v_active := coalesce((p_mapping ->> 'active')::boolean, v_old.active, true);
  v_pref := public.stock_config_bool(p_mapping, 'preferred', 'preferred', coalesce(v_old.preferred, false));
  v_desc := case when p_mapping ? 'purchase_description' then nullif(btrim(coalesce(p_mapping ->> 'purchase_description', '')), '') else v_old.purchase_description end;
  v_price := public.stock_config_whole(p_mapping, 'net_price_cents', 'net_price_cents', v_old.net_price_cents);
  v_currency := case when p_mapping ? 'price_currency' then nullif(btrim(coalesce(p_mapping ->> 'price_currency', '')), '') else v_old.price_currency end;
  v_min := public.stock_config_number(p_mapping, 'min_order_quantity', 'min_order_quantity', v_old.min_order_quantity);
  v_multiple := public.stock_config_number(p_mapping, 'order_multiple', 'order_multiple', v_old.order_multiple);
  v_lead := public.stock_config_whole(p_mapping, 'lead_days', 'lead_days', v_old.lead_days);

  if v_supplier is null or not exists (select 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('supplier_id', 'supplier_foreign');
  end if;
  if v_item is null or not exists (select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('item_id', 'item_foreign');
  end if;
  if v_variant is not null and not exists (select 1 from public.item_variants x
       where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  if char_length(v_ref) not between 1 and 80 then perform public.stock_config_refuse('article_ref', 'code_malformed'); end if;
  if v_unit is not null and not exists (select 1 from public.item_units u where u.item_id = v_item and u.unit = v_unit) then
    perform public.stock_config_refuse('purchase_unit', 'unit_not_of_item');
  end if;
  if exists (select 1 from public.supplier_item_mappings m where m.supplier_id = v_supplier and m.article_ref = v_ref
              and m.id is distinct from p_mapping_id) then
    perform public.stock_config_refuse('article_ref', 'mapping_duplicate');
  end if;

  if v_desc is not null and char_length(v_desc) > 200 then perform public.stock_config_refuse('purchase_description', 'out_of_range'); end if;
  if v_price is not null and v_price < 0 then perform public.stock_config_refuse('net_price_cents', 'out_of_range'); end if;
  if v_currency is not null and not exists (select 1 from public.currency_reference c where c.code = v_currency) then
    perform public.stock_config_refuse('price_currency', 'currency_unknown');
  end if;
  if v_price is not null and v_currency is null then perform public.stock_config_refuse('price_currency', 'price_needs_currency'); end if;
  if v_min is not null and v_min <= 0 then perform public.stock_config_refuse('min_order_quantity', 'out_of_range'); end if;
  if v_multiple is not null and v_multiple <= 0 then perform public.stock_config_refuse('order_multiple', 'out_of_range'); end if;
  if v_min is not null and v_multiple is not null and mod(v_min, v_multiple) <> 0 then
    perform public.stock_config_refuse('min_order_quantity', 'not_a_multiple');
  end if;
  if v_lead is not null and v_lead not between 0 and 365 then perform public.stock_config_refuse('lead_days', 'out_of_range'); end if;

  -- one preferred article per item and variant
  if v_pref and v_active and exists (select 1 from public.supplier_item_mappings m
       where m.item_id = v_item and m.variant_id is not distinct from v_variant and m.preferred and m.active
         and m.id is distinct from p_mapping_id) then
    perform public.stock_config_refuse('preferred', 'preferred_twice');
  end if;
  if p_mapping_id is null then
    insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref, purchase_unit, active, preferred,
      purchase_description, net_price_cents, price_currency, min_order_quantity, order_multiple, lead_days)
    values (p_workspace_id, v_supplier, v_item, v_variant, v_ref, v_unit, v_active, v_pref,
      v_desc, v_price, v_currency, v_min, v_multiple, v_lead::integer)
    returning id, revision into v_id, v_rev;
  else
    update public.supplier_item_mappings
       set supplier_id = v_supplier, item_id = v_item, variant_id = v_variant, article_ref = v_ref,
           purchase_unit = v_unit, active = v_active, preferred = v_pref,
           purchase_description = v_desc, net_price_cents = v_price, price_currency = v_currency,
           min_order_quantity = v_min, order_multiple = v_multiple, lead_days = v_lead::integer, revision = revision + 1
     where id = p_mapping_id returning id, revision into v_id, v_rev;
  end if;
  v_result := jsonb_build_object('mapping_id', v_id, 'revision', v_rev, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'supplier_item_mapping_save', v_digest, v_result);
  return v_result;
end;
$fn$;
revoke execute on function public.save_supplier_item_mapping_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_supplier_item_mapping_v1(uuid, uuid, integer, uuid, jsonb) to authenticated;

-- restates 0836: 5 of 171 lines change
create or replace function public.save_stock_location_v1(
  p_workspace_id uuid,
  p_place_id uuid,
  p_expected_revision integer,
  p_request_id uuid,
  p_place jsonb
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_old public.stock_locations;
  v_kind text;
  v_code text;
  v_name text;
  v_barcode text;
  v_parent uuid;
  v_active boolean;
  v_receives boolean;
  v_pick text;
  v_level int;
  v_plevel int;
  v_walk uuid;
  v_hops int := 0;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_place), '') <> 'object'
     or (p_place_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_location_save|' || coalesce(p_place_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_place::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_location_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;

  if p_place_id is not null then
    select * into v_old from public.stock_locations
     where id = p_place_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then
      raise exception 'not a place of this business' using errcode = 'DKG05';
    end if;
    if v_old.kind = 'in_transit' or exists (select 1 from public.stock_location_kinds k where k.key = v_old.kind and k.virtual) then
      perform public.stock_config_refuse('place', 'location_virtual');
    end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this place changed since it was read' using errcode = 'DKG10';
    end if;
  end if;

  v_kind := coalesce(nullif(p_place ->> 'kind', ''), v_old.kind);
  v_code := btrim(coalesce(p_place ->> 'code', v_old.code, ''));
  v_name := coalesce(p_place ->> 'name', v_old.name, '');
  v_barcode := case when p_place ? 'barcode' then nullif(btrim(coalesce(p_place ->> 'barcode', '')), '')
                    else v_old.barcode end;
  v_parent := case when p_place ? 'parent_id' then public.stock_config_uuid(p_place, 'parent_id', 'parent_id')
                   else v_old.parent_id end;
  v_active := public.stock_config_bool(p_place, 'active', 'active', coalesce(v_old.active, true));
  v_receives := public.stock_config_bool(p_place, 'receives_from_suppliers', 'receives_from_suppliers',
                                         coalesce(v_old.receives_from_suppliers, true));
  v_pick := case when p_place ? 'pick_role' then nullif(btrim(coalesce(p_place ->> 'pick_role', '')), '')
                 else v_old.pick_role end;
  if v_pick is not null and v_pick not in ('picking', 'reserve') then
    perform public.stock_config_refuse('pick_role', 'pick_role_unknown');
  end if;

  if v_kind is null or not exists (select 1 from public.stock_location_kinds k where k.key = v_kind) then
    perform public.stock_config_refuse('kind', 'kind_unknown');
  end if;
  if v_kind = 'in_transit' or exists (select 1 from public.stock_location_kinds k where k.key = v_kind and k.virtual) then
    perform public.stock_config_refuse('kind', 'location_virtual');
  end if;
  if v_code !~ '^[0-9A-Za-z._/-]{1,40}$' then
    perform public.stock_config_refuse('code', 'code_malformed');
  end if;
  if char_length(v_name) > 120 then perform public.stock_config_refuse('name', 'too_long'); end if;
  if v_barcode is not null and v_barcode !~ '^[0-9A-Za-z._/-]{1,64}$' then
    perform public.stock_config_refuse('barcode', 'code_malformed');
  end if;
  -- a code is unique among the places under the same parent (the address makes the whole unique)
  if exists (select 1 from public.stock_locations l where l.workspace_id = p_workspace_id and l.code = v_code
              and l.parent_id is not distinct from v_parent and l.id is distinct from p_place_id) then
    perform public.stock_config_refuse('code', 'code_duplicate');
  end if;
  if v_barcode is not null and exists (select 1 from public.stock_locations l
       where l.workspace_id = p_workspace_id and l.barcode = v_barcode and l.id is distinct from p_place_id) then
    perform public.stock_config_refuse('barcode', 'code_duplicate');
  end if;

  if v_parent is not null then
    if v_parent = p_place_id then perform public.stock_config_refuse('parent_id', 'location_cycle'); end if;
    if not exists (select 1 from public.stock_locations l where l.id = v_parent and l.workspace_id = p_workspace_id) then
      perform public.stock_config_refuse('parent_id', 'location_parent_foreign');
    end if;
    if exists (select 1 from public.stock_locations l join public.stock_location_kinds k on k.key = l.kind
                where l.id = v_parent and (k.virtual or l.kind = 'in_transit')) then
      perform public.stock_config_refuse('parent_id', 'location_virtual');
    end if;
    if v_active and not exists (select 1 from public.stock_locations l where l.id = v_parent and l.active) then
      perform public.stock_config_refuse('parent_id', 'parent_inactive');
    end if;
    v_walk := v_parent;
    while v_walk is not null and v_hops < 1000 loop
      if v_walk = p_place_id then perform public.stock_config_refuse('parent_id', 'location_cycle'); end if;
      select parent_id into v_walk from public.stock_locations where id = v_walk;
      v_hops := v_hops + 1;
    end loop;
  end if;

  -- the level rule (#4293): a place of a level sits only under the level directly above it, a
  -- site (or the legacy warehouse) at the root. Checked when a place is made or its kind or
  -- parent changes, so a place made before the levels stays editable.
  select k.level into v_level from public.stock_location_kinds k where k.key = v_kind;
  if v_level is not null
     and (p_place_id is null or v_kind is distinct from v_old.kind or v_parent is distinct from v_old.parent_id) then
    if v_parent is null then
      if v_level <> 1 then perform public.stock_config_refuse('parent_id', 'level_parent_missing'); end if;
    else
      select k.level into v_plevel from public.stock_locations l
        join public.stock_location_kinds k on k.key = l.kind where l.id = v_parent
       for share of l;
      -- (the parent is read under a share lock: a concurrent change of its kind holds it for
      -- update, so a child made meanwhile waits and reads the new kind)
      if v_plevel is distinct from v_level - 1 then
        perform public.stock_config_refuse('parent_id', 'level_parent_wrong');
      end if;
    end if;
  end if;
  if p_place_id is not null and v_kind is distinct from v_old.kind
     and exists (select 1 from public.stock_locations c join public.stock_location_kinds ck on ck.key = c.kind
                  where c.parent_id = p_place_id and ck.level is not null and ck.level is distinct from v_level + 1) then
    perform public.stock_config_refuse('kind', 'level_children_wrong');
  end if;
  -- only a site says whether it receives from suppliers, only a place below it is picking or reserve
  if v_level is distinct from 1 then v_receives := true; end if;
  if v_level = 1 then v_pick := null; end if;
  if p_place_id is not null
     and p_place_id = public.stock_place(p_workspace_id, 'warehouse')
     and (not v_active or v_kind <> v_old.kind) then
    perform public.stock_config_refuse('active', 'location_default');
  end if;

  if p_place_id is not null and v_old.active and not v_active then
    if exists (select 1 from public.stock_balances b where b.location_id = p_place_id and b.quantity <> 0) then
      perform public.stock_config_refuse('active', 'location_occupied');
    end if;
    if exists (select 1 from public.stock_locations c where c.parent_id = p_place_id and c.active) then
      perform public.stock_config_refuse('active', 'location_has_children');
    end if;
  end if;
  if p_place_id is null then
    insert into public.stock_locations (workspace_id, parent_id, kind, code, name, barcode, active,
                                        receives_from_suppliers, pick_role)
    values (p_workspace_id, v_parent, v_kind, v_code, v_name, v_barcode, v_active, v_receives, v_pick)
    returning id, revision into v_id, v_rev;
  else
    update public.stock_locations
       set parent_id = v_parent, kind = v_kind, code = v_code, name = v_name, barcode = v_barcode,
           active = v_active, receives_from_suppliers = v_receives, pick_role = v_pick,
           revision = revision + 1
     where id = p_place_id
    returning id, revision into v_id, v_rev;
  end if;
  v_result := jsonb_build_object('place_id', v_id, 'revision', v_rev, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'stock_location_save', v_digest, v_result);
  return v_result;
end;
$fn$;
revoke execute on function public.save_stock_location_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_stock_location_v1(uuid, uuid, integer, uuid, jsonb) to authenticated;

-- restates 0836: 7 of 243 lines change
create or replace function public.save_stock_item_v1(
  p_workspace_id uuid,
  p_item_id uuid,
  p_expected_revision integer,
  p_request_id uuid,
  p_item jsonb
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_item public.services;
  v_inventory text;
  v_tracking text;
  v_shelf int;
  v_stockable boolean;
  v_units jsonb := coalesce(p_item -> 'units', '[]'::jsonb);
  v_codes jsonb := coalesce(p_item -> 'codes', '[]'::jsonb);
  v_units_given boolean := p_item ? 'units';
  v_codes_given boolean := p_item ? 'codes';
  e jsonb;
  i int := 0;
  v_unit text;
  v_num bigint;
  v_den bigint;
  v_kind text;
  v_code text;
  v_seen text[] := array[]::text[];
  v_resulting text[];
  v_codes_seen text[] := array[]::text[];
  v_buys int := 0;
  v_sells int := 0;
  v_dim_old text;
  v_dim_new text;
  v_result jsonb;
  v_kept_codes jsonb;
begin
  v_me := public.stock_config_actor(p_workspace_id);
  if p_request_id is null or p_expected_revision is null
     or coalesce(jsonb_typeof(p_item), '') <> 'object'
     or jsonb_typeof(v_units) <> 'array' or jsonb_typeof(v_codes) <> 'array'
     or jsonb_array_length(v_units) > 50 or jsonb_array_length(v_codes) > 50 then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_item_save|' || p_item_id::text || '|' || p_expected_revision::text || '|' || p_item::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_item_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;

  select * into v_item from public.services
   where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  if v_item.stock_revision <> p_expected_revision then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;

  v_stockable := public.stock_config_bool(p_item, 'stockable', 'stockable', v_item.stockable);
  v_inventory := coalesce(nullif(p_item ->> 'inventory_unit', ''), v_item.inventory_unit);
  v_tracking := coalesce(nullif(p_item ->> 'tracking', ''), v_item.tracking);
  v_shelf := case when p_item ? 'shelf_life_days' then public.stock_config_int(p_item, 'shelf_life_days', 'shelf_life_days')
                  else v_item.shelf_life_days end;
  if (v_inventory is distinct from v_item.inventory_unit or v_tracking is distinct from v_item.tracking)
     and exists (select 1 from public.stock_movements m where m.item_id = v_item.id) then
    raise exception 'this item has stock movements: its unit and tracking stay as they were written'
      using errcode = 'DKG08';
  end if;
  if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory and not archived) then
    perform public.stock_config_refuse('inventory_unit', 'unit_unknown');
  end if;
  if v_tracking not in ('none', 'lot', 'expiry', 'serial') then
    perform public.stock_config_refuse('tracking', 'tracking_unsupported');
  end if;
  if v_tracking = 'serial' and not public.feature_effective(p_workspace_id, 'stockTags') then
    perform public.stock_config_refuse('tracking', 'tags_off');
  end if;
  if v_shelf is not null and v_shelf not between 1 and 36500 then
    perform public.stock_config_refuse('shelf_life_days', 'out_of_range');
  end if;
  if not v_stockable and v_item.stockable
     and exists (select 1 from public.stock_balances b where b.item_id = v_item.id and b.quantity <> 0) then
    perform public.stock_config_refuse('stockable', 'stock_on_hand');
  end if;
  if v_inventory <> v_item.inventory_unit
     and (case when v_units_given then jsonb_array_length(v_units) > 0
               else exists (select 1 from public.item_units u where u.item_id = p_item_id) end) then
    select dimension into v_dim_old from public.workspace_units where workspace_id = p_workspace_id and code = v_item.inventory_unit;
    select dimension into v_dim_new from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory;
    if v_dim_old is distinct from v_dim_new then
      perform public.stock_config_refuse('inventory_unit', 'dimension_mismatch');
    end if;
  end if;

  for e in select value from jsonb_array_elements(v_units) loop
    i := i + 1;
    v_unit := btrim(coalesce(e ->> 'unit', ''));
    if char_length(v_unit) not between 1 and 30 then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_unknown');
    end if;
    if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_unit) then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_unknown');
    end if;
    if v_unit = v_inventory then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'registry_unit');
    end if;
    if v_unit = any (v_seen) then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_duplicate');
    end if;
    v_seen := v_seen || v_unit;
    begin
      v_num := (e ->> 'factor_num')::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range then
      perform public.stock_config_refuse(format('units[%s].factor_num', i - 1), 'factor_invalid');
    end;
    begin
      v_den := (e ->> 'factor_den')::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range then
      perform public.stock_config_refuse(format('units[%s].factor_den', i - 1), 'factor_invalid');
    end;
    if v_num is null or v_num <= 0 or v_num > 1000000000 then
      perform public.stock_config_refuse(format('units[%s].factor_num', i - 1), 'factor_invalid');
    end if;
    if v_den is null or v_den <= 0 or v_den > 1000000000 then
      perform public.stock_config_refuse(format('units[%s].factor_den', i - 1), 'factor_invalid');
    end if;
    if nullif(e ->> 'price_cents', '') is not null
       and ((e ->> 'price_cents') !~ '^[0-9]{1,10}$' or (e ->> 'price_cents')::bigint > 2000000000) then
      perform public.stock_config_refuse(format('units[%s].price_cents', i - 1), 'price_invalid');
    end if;
    if public.stock_config_bool(e, 'default_purchase', format('units[%s].default_purchase', i - 1), false) then v_buys := v_buys + 1; end if;
    if public.stock_config_bool(e, 'default_sale', format('units[%s].default_sale', i - 1), false) then v_sells := v_sells + 1; end if;
  end loop;
  if v_buys > 1 then perform public.stock_config_refuse('units', 'default_purchase_twice'); end if;
  if v_sells > 1 then perform public.stock_config_refuse('units', 'default_sale_twice'); end if;

  -- the units the item will have: the request's, or what it has now
  v_resulting := case when v_units_given then v_seen
                      else coalesce((select array_agg(u.unit) from public.item_units u where u.item_id = p_item_id), array[]::text[]) end;

  i := 0;
  for e in select value from jsonb_array_elements(v_codes) loop
    i := i + 1;
    v_code := btrim(coalesce(e ->> 'code', ''));
    v_kind := coalesce(e ->> 'kind', '');
    v_unit := nullif(btrim(coalesce(e ->> 'unit', '')), '');
    if nullif(e ->> 'variant_id', '') is not null and not exists (select 1 from public.item_variants x
         where x.id = nullif(e ->> 'variant_id', '')::uuid and x.workspace_id = p_workspace_id and x.item_id = p_item_id) then
      perform public.stock_config_refuse(format('codes[%s].variant_id', i - 1), 'variant_unknown');
    end if;
    if v_kind not in ('gtin', 'own') then
      perform public.stock_config_refuse(format('codes[%s].kind', i - 1), 'kind_unknown');
    end if;
    if v_code !~ '^[0-9A-Za-z._/-]{1,64}$' then
      perform public.stock_config_refuse(format('codes[%s].code', i - 1), 'code_malformed');
    end if;
    if v_kind = 'gtin' then
      if v_code !~ '^[0-9]+$' or char_length(v_code) not in (8, 12, 13, 14) then
        perform public.stock_config_refuse(format('codes[%s].code', i - 1), 'gtin_length');
      end if;
      if not public.stock_gtin_valid(v_code) then
        perform public.stock_config_refuse(format('codes[%s].code', i - 1), 'gtin_check');
      end if;
    end if;
    if v_unit is not null and not (v_unit = any (v_resulting)) then
      perform public.stock_config_refuse(format('codes[%s].unit', i - 1), 'unit_unknown');
    end if;
    if v_code = any (v_codes_seen)
       or exists (select 1 from public.item_codes c
                   where c.workspace_id = p_workspace_id and c.code = v_code and c.item_id <> p_item_id) then
      perform public.stock_config_refuse(format('codes[%s].code', i - 1), 'code_duplicate');
    end if;
    v_codes_seen := v_codes_seen || v_code;
  end loop;

  -- a code the request does not mention keeps its unit: that unit stays
  if v_units_given and not v_codes_given and exists (select 1 from public.item_codes c
       where c.item_id = p_item_id and c.unit is not null and not (c.unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'code_unit_removed');
  end if;

  -- Everything is valid: the first movement's unit and tracking guard (DKG08)
  -- still decides the inventory unit and the tracking of an item in use.
  if v_units_given and exists (select 1 from public.supplier_item_mappings mp
        where mp.item_id = p_item_id and mp.purchase_unit is not null and not (mp.purchase_unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'unit_in_use');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit, 'variant_id', c.variant_id)), '[]'::jsonb)
    into v_kept_codes from public.item_codes c where c.item_id = p_item_id;
  update public.services
     set stockable = v_stockable,
         purchasable = public.stock_config_bool(p_item, 'purchasable', 'purchasable', purchasable),
         sellable = public.stock_config_bool(p_item, 'sellable', 'sellable', sellable),
         inventory_unit = v_inventory, tracking = v_tracking, shelf_life_days = v_shelf,
         tag_mode = case when v_tracking = 'serial' then 'per_unit' else tag_mode end,
         group_overrides = case when group_id is null then group_overrides else
           (select coalesce(array_agg(distinct x), '{}'::text[]) from unnest(group_overrides || array_remove(array[
              case when v_tracking is distinct from v_item.tracking then 'tracking' end,
              case when v_inventory is distinct from v_item.inventory_unit then 'inventory_unit' end,
              case when v_shelf is distinct from v_item.shelf_life_days then 'shelf_life_days' end], null)) x) end,
         stock_revision = stock_revision + 1
   where id = p_item_id;
  if v_units_given or v_codes_given then
    delete from public.item_codes where item_id = p_item_id and (v_codes_given or v_units_given);
  end if;
  if v_units_given then
    delete from public.item_units where item_id = p_item_id and not (unit = any (v_seen));
    update public.item_units set default_purchase = false, default_sale = false where item_id = p_item_id;
  end if;
  for e in select value from jsonb_array_elements(case when v_units_given then v_units else '[]'::jsonb end) loop
    insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, default_purchase, default_sale, price_cents)
    values (p_workspace_id, p_item_id, btrim(e ->> 'unit'), (e ->> 'factor_num')::bigint, (e ->> 'factor_den')::bigint,
            coalesce((e ->> 'default_purchase')::boolean, false), coalesce((e ->> 'default_sale')::boolean, false),
            nullif(e ->> 'price_cents', '')::bigint)
    on conflict (item_id, unit) do update
      set factor_num = excluded.factor_num, factor_den = excluded.factor_den,
          default_purchase = excluded.default_purchase, default_sale = excluded.default_sale, price_cents = excluded.price_cents;
  end loop;
  -- an item's codes are rewritten with its units (a code may name a unit): when
  -- only the units are sent, the codes already kept are put back
  for e in select value from jsonb_array_elements(case when v_codes_given then v_codes else v_kept_codes end) loop
    insert into public.item_codes (workspace_id, item_id, unit, code, kind, variant_id)
    values (p_workspace_id, p_item_id, nullif(btrim(coalesce(e ->> 'unit', '')), ''), btrim(e ->> 'code'), e ->> 'kind',
            nullif(e ->> 'variant_id', '')::uuid);
  end loop;

  -- COMPATIBILITY (dropped with the next major version): the unit an older editor flags as the default sale or purchase unit becomes the
  -- item's own value, where the caller may see the finances (what an item sells for is theirs); it is the same value item_units_save_v1 keeps
  if v_units_given and public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'viewFinances') then
    update public.services s
       set default_sale_unit = u.unit, default_sale_factor_num = u.factor_num, default_sale_factor_den = u.factor_den,
           default_sale_price_cents = u.price_cents
      from public.item_units u where u.item_id = s.id and u.default_sale and s.id = p_item_id;
    update public.services s
       set default_purchase_unit = u.unit, default_purchase_factor_num = u.factor_num, default_purchase_factor_den = u.factor_den
      from public.item_units u where u.item_id = s.id and u.default_purchase and s.id = p_item_id;
  end if;
  v_result := jsonb_build_object('item_id', p_item_id, 'revision', p_expected_revision + 1, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'stock_item_save', v_digest, v_result);
  return v_result;
end;
$fn$;
revoke execute on function public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1199);
