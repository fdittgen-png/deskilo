-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (six nullable columns on supplier_item_mappings; save_supplier_item_mapping_v1 restated by an anchored patch; one new reader)
--
-- #4521 (STK-12, #4500 package 5) -- the supplier-article mapping gains what a purchase needs, and an order line starts from it:
--   * purchase_description (1..200 characters), net_price_cents per purchase unit (>= 0), price_currency (a code of
--     currency_reference, #4501), min_order_quantity (> 0), order_multiple (> 0), lead_days (0..365). All optional.
--   * A price needs a currency; the minimum is a multiple of the order multiple. The table's own checks say so, and the command
--     refuses with the field and the reason (DKG11, like every refusal of the stock configuration): price_needs_currency,
--     currency_unknown, not_a_multiple, out_of_range.
--   * supplier_item_terms_v1(workspace, supplier, item, variant) is the ONE reader: the terms of the active mapping of that supplier
--     for the item and variant -- the variant's own mapping first, else the item's mapping without a variant, the preferred one first.
--     Order lines read only through it (whoever reads the articles or places orders, with stockManagement on); nothing else reads the
--     columns, so an order stores what was entered and a later change to a mapping never rewrites one.
--   * No new flag: the columns, the editor and the reader are stockManagement's. The table is exported with every column
--     (workspace_export_sources); a mapping holds no personal data.

-- audience: all row readers (an article's terms are read with the article; the one reader of them is supplier_item_terms_v1)
alter table public.supplier_item_mappings
  add column purchase_description text,
  add column net_price_cents bigint,
  add column price_currency text references public.currency_reference (code),
  add column min_order_quantity numeric,
  add column order_multiple numeric,
  add column lead_days integer;

alter table public.supplier_item_mappings
  add constraint supplier_item_mappings_description_check
    check (purchase_description is null or char_length(purchase_description) between 1 and 200),
  add constraint supplier_item_mappings_price_check check (net_price_cents is null or net_price_cents >= 0),
  add constraint supplier_item_mappings_price_currency_check check (net_price_cents is null or price_currency is not null),
  add constraint supplier_item_mappings_minimum_check check (min_order_quantity is null or min_order_quantity > 0),
  add constraint supplier_item_mappings_multiple_check check (order_multiple is null or order_multiple > 0),
  add constraint supplier_item_mappings_multiple_of_check
    check (min_order_quantity is null or order_multiple is null or mod(min_order_quantity, order_multiple) = 0),
  add constraint supplier_item_mappings_lead_check check (lead_days is null or lead_days between 0 and 365);

-- ── readers of the request's numbers: a value that is not one is a refusal of its field, never a raw cast error ──────
create or replace function public.stock_config_number(p_obj jsonb, p_key text, p_field text, p_default numeric)
returns numeric language plpgsql immutable set search_path = public as $fn$
begin
  if not (p_obj ? p_key) then return p_default; end if;
  if p_obj -> p_key = 'null'::jsonb or p_obj ->> p_key = '' then return null; end if;
  return (p_obj ->> p_key)::numeric;
exception when invalid_text_representation or numeric_value_out_of_range then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$fn$;
revoke execute on function public.stock_config_number(jsonb, text, text, numeric) from public, anon, authenticated;

create or replace function public.stock_config_whole(p_obj jsonb, p_key text, p_field text, p_default bigint)
returns bigint language plpgsql immutable set search_path = public as $fn$
declare
  v numeric := public.stock_config_number(p_obj, p_key, p_field, p_default);
begin
  if v is not null and v <> trunc(v) then perform public.stock_config_refuse(p_field, 'malformed'); end if;
  return v::bigint;
exception when numeric_value_out_of_range then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$fn$;
revoke execute on function public.stock_config_whole(jsonb, text, text, bigint) from public, anon, authenticated;

-- ── the save command reads and checks the six fields (an anchored patch of the live body) ──────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language plpgsql as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', left(p_old, 60), 'reason', 'anchor_missing'), '1007: anchor not found exactly once');
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_supplier_item_mapping_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  -- the six fields are declared
  v_def := pg_temp.anchor_replace(v_def,
    $a$  v_pref boolean;
$a$,
    $a$  v_pref boolean;
  v_desc text;
  v_price bigint;
  v_currency text;
  v_min numeric;
  v_multiple numeric;
  v_lead bigint;
$a$);
  -- and read: a key absent keeps the old value, null clears it
  v_def := pg_temp.anchor_replace(v_def,
    $a$  v_pref := public.stock_config_bool(p_mapping, 'preferred', 'preferred', coalesce(v_old.preferred, false));
$a$,
    $a$  v_pref := public.stock_config_bool(p_mapping, 'preferred', 'preferred', coalesce(v_old.preferred, false));
  v_desc := case when p_mapping ? 'purchase_description' then nullif(btrim(coalesce(p_mapping ->> 'purchase_description', '')), '') else v_old.purchase_description end;
  v_price := public.stock_config_whole(p_mapping, 'net_price_cents', 'net_price_cents', v_old.net_price_cents);
  v_currency := case when p_mapping ? 'price_currency' then nullif(btrim(coalesce(p_mapping ->> 'price_currency', '')), '') else v_old.price_currency end;
  v_min := public.stock_config_number(p_mapping, 'min_order_quantity', 'min_order_quantity', v_old.min_order_quantity);
  v_multiple := public.stock_config_number(p_mapping, 'order_multiple', 'order_multiple', v_old.order_multiple);
  v_lead := public.stock_config_whole(p_mapping, 'lead_days', 'lead_days', v_old.lead_days);
$a$);
  -- checked, each with its field and its reason
  v_def := pg_temp.anchor_replace(v_def,
    $a$  -- one preferred article per item and variant
$a$,
    $a$  if v_desc is not null and char_length(v_desc) > 200 then perform public.stock_config_refuse('purchase_description', 'out_of_range'); end if;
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
$a$);
  -- written, on a new row
  v_def := pg_temp.anchor_replace(v_def,
    $a$    insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref, purchase_unit, active, preferred)
    values (p_workspace_id, v_supplier, v_item, v_variant, v_ref, v_unit, v_active, v_pref)$a$,
    $a$    insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref, purchase_unit, active, preferred,
      purchase_description, net_price_cents, price_currency, min_order_quantity, order_multiple, lead_days)
    values (p_workspace_id, v_supplier, v_item, v_variant, v_ref, v_unit, v_active, v_pref,
      v_desc, v_price, v_currency, v_min, v_multiple, v_lead::integer)$a$);
  -- and on a changed one
  v_def := pg_temp.anchor_replace(v_def,
    $a$purchase_unit = v_unit, active = v_active, preferred = v_pref, revision = revision + 1$a$,
    $a$purchase_unit = v_unit, active = v_active, preferred = v_pref,
           purchase_description = v_desc, net_price_cents = v_price, price_currency = v_currency,
           min_order_quantity = v_min, order_multiple = v_multiple, lead_days = v_lead::integer, revision = revision + 1$a$);
  execute v_def;
end
$patch$;

-- ── the one reader of the terms ──────────────────────────────────────────────────────────────────────────────────
-- The terms of the active mapping of [p_supplier_id] for the item and variant: the variant's own mapping first, else the item's
-- mapping without a variant; the preferred article first, then the reference. Null where there is none (or the stock is off).
create or replace function public.supplier_item_terms_v1(p_workspace_id uuid, p_supplier_id uuid, p_item_id uuid, p_variant_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.supplier_item_mappings;
begin
  -- who may read: whoever reads the articles themselves (viewStock or manageStock, the table's own policy) and whoever places orders
  begin
    perform public.command_actor(p_workspace_id, 'managePurchases', null, 'not allowed to read what a supplier sells');
  exception when sqlstate 'DKN01' then
    begin
      perform public.command_actor(p_workspace_id, 'manageStock', null, 'not allowed to read what a supplier sells');
    exception when sqlstate 'DKN01' then
      perform public.command_actor(p_workspace_id, 'viewStock', null, 'not allowed to read what a supplier sells');
    end;
  end;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then return null; end if;
  select * into v_row from public.supplier_item_mappings m
   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier_id and m.item_id = p_item_id and m.active
     and (m.variant_id is null or m.variant_id is not distinct from p_variant_id)
   order by (m.variant_id is not null) desc, m.preferred desc, m.article_ref, m.id
   limit 1;
  if v_row.id is null then return null; end if;
  return jsonb_build_object(
    'mapping_id', v_row.id,
    'article_ref', v_row.article_ref,
    'purchase_unit', v_row.purchase_unit,
    'purchase_description', v_row.purchase_description,
    'net_price_cents', v_row.net_price_cents,
    'price_currency', v_row.price_currency,
    'min_order_quantity', v_row.min_order_quantity,
    'order_multiple', v_row.order_multiple,
    'lead_days', v_row.lead_days);
end;
$fn$;
revoke execute on function public.supplier_item_terms_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.supplier_item_terms_v1(uuid, uuid, uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1007);
