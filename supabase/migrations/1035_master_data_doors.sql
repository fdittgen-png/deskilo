-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (three guard triggers and their functions, one import helper; item_group_check_value, save_stock_item_v1 and import_workspace_configuration
--  patched at asserted anchors of their live definitions; no column, no signature and no stored value changes)
--
-- #4539 -- a VAT rate and a unit hold a value of the business's own list, whatever writes them.
--   * A package's, an accessory's and the subscription's VAT rate (packages.vat_rate_id, accessories.vat_rate_id,
--     workspaces.subscription_vat_rate_id) is an active rate of the same business when it is set or changed: vat_rate_in_business()
--     refuses another value with DKG11 {"field": <column>, "reason": "vat_rate_unknown"}, as the commands do. A rate a row already holds
--     stays when the rate is retired later.
--   * An item's sale, purchase and receive unit (services.default_sale_unit, default_purchase_unit, default_receive_unit) is an active unit of
--     the business when it is set or changed: services_units_known() refuses another with DKG11 {"field": <column>, "reason": "unit_unknown"},
--     as item_units_save_v1 does. A unit an item already holds stays when the unit is archived later.
--   * An archived unit is not set as an inventory, sale, purchase or receive unit by the item and group commands (item_group_check_value, so
--     item_group_save_v1 and item_override_save_v1) nor as the inventory unit by save_stock_item_v1 (so create_stock_item_v1): DKG11 unit_unknown.
--   * The configuration import names a VAT rate by its label (services, packages, accessories, credit products, the subscription): the label
--     is an active rate of the business, or the import stops with DKG11 {"field": "vat_rate", "reason": "vat_rate_unknown", "label": ...};
--     a row that already holds the retired rate of that label keeps it. Among rates of one label the active one is taken.
-- Every refusal carries DKG11, the code the commands give for the same value (pgTAP 636, 637, 638).

create or replace function pg_temp.anchor_n(p_def text, p_old text, p_new text, p_count int, p_what text)
returns text language plpgsql as $fn$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> p_count then
    raise exception '1035: % is not found % time(s)', p_what, p_count using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

-- ── a VAT rate is an active rate of the row's business ──────────────────────────────────────────────────
-- tg_argv[0]: the column of the rate; tg_argv[1]: the column of the business. Checked when the rate is set or changed, or the row moves.
create or replace function public.vat_rate_in_business()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_rate uuid := (v_new ->> tg_argv[0])::uuid;
  v_ws uuid := (v_new ->> tg_argv[1])::uuid;
begin
  if v_rate is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and v_rate is not distinct from (v_old ->> tg_argv[0])::uuid
     and v_ws is not distinct from (v_old ->> tg_argv[1])::uuid then
    return new;
  end if;
  if not exists (select 1 from public.vat_rates r where r.id = v_rate and r.workspace_id = v_ws and r.active) then
    perform public.stock_config_refuse(tg_argv[0], 'vat_rate_unknown');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.vat_rate_in_business() from public, anon, authenticated;

drop trigger if exists vat_rate_in_business on public.packages;
create trigger vat_rate_in_business before insert or update of vat_rate_id, workspace_id on public.packages
  for each row execute function public.vat_rate_in_business('vat_rate_id', 'workspace_id');
drop trigger if exists vat_rate_in_business on public.accessories;
create trigger vat_rate_in_business before insert or update of vat_rate_id, workspace_id on public.accessories
  for each row execute function public.vat_rate_in_business('vat_rate_id', 'workspace_id');
drop trigger if exists vat_rate_in_business on public.workspaces;
create trigger vat_rate_in_business before insert or update of subscription_vat_rate_id on public.workspaces
  for each row execute function public.vat_rate_in_business('subscription_vat_rate_id', 'id');

-- ── an item's sale, purchase and receive unit is an active unit of its business ─────────────────────────────
create or replace function public.services_units_known()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_col text;
  v_unit text;
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_moved boolean := tg_op = 'UPDATE' and new.workspace_id is distinct from old.workspace_id;
begin
  foreach v_col in array array['default_sale_unit', 'default_purchase_unit', 'default_receive_unit'] loop
    v_unit := v_new ->> v_col;
    continue when v_unit is null;
    continue when tg_op = 'UPDATE' and not v_moved and v_unit is not distinct from v_old ->> v_col;
    if not exists (select 1 from public.workspace_units u where u.workspace_id = new.workspace_id and u.code = v_unit and not u.archived) then
      perform public.stock_config_refuse(v_col, 'unit_unknown');
    end if;
  end loop;
  return new;
end;
$fn$;
revoke execute on function public.services_units_known() from public, anon, authenticated;

drop trigger if exists services_units_known on public.services;
create trigger services_units_known
  before insert or update of default_sale_unit, default_purchase_unit, default_receive_unit, workspace_id on public.services
  for each row execute function public.services_units_known();

-- ── the commands set no archived unit ────────────────────────────────────────────────────────────────────
do $units$
declare
  v_def text := pg_get_functiondef('public.item_group_check_value(uuid, text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_n(v_def, $a$u.code = p_value #>> '{}')$a$, $a$u.code = p_value #>> '{}' and not u.archived)$a$, 3,
    'the unit checks of item_group_check_value');
  execute v_def;
  v_def := pg_get_functiondef('public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_n(v_def,
    $a$if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory) then$a$,
    $a$if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory and not archived) then$a$, 1,
    'the inventory unit check of save_stock_item_v1');
  execute v_def;
end
$units$;

-- ── the import names an active VAT rate of the business ──────────────────────────────────────────────────
-- The rate of [p_workspace_id] labelled [p_label] (the active one first); none for an empty label. A label that names no rate of the business,
-- or only a retired one the row does not already hold ([p_held]), stops the import.
create or replace function public.import_vat_rate_id(p_workspace_id uuid, p_label text, p_held uuid default null)
returns uuid language plpgsql stable set search_path = public as $fn$
declare
  v_id uuid;
  v_active boolean;
begin
  if nullif(btrim(coalesce(p_label, '')), '') is null then
    return null;
  end if;
  select r.id, r.active into v_id, v_active from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.label = p_label
   order by r.active desc, r.created_at limit 1;
  if v_id is null or (not v_active and v_id is distinct from p_held) then
    perform public.refuse('DKG11', jsonb_build_object('field', 'vat_rate', 'reason', 'vat_rate_unknown', 'label', p_label),
      format('the VAT rate %s is not an active rate of this business', p_label));
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.import_vat_rate_id(uuid, text, uuid) from public, anon, authenticated;

do $import$
declare
  v_def text := pg_get_functiondef('public.import_workspace_configuration(uuid, jsonb, text)'::regprocedure);
begin
  -- a row that is updated keeps the retired rate it holds
  v_def := pg_temp.anchor_n(v_def,
    $a$vat_rate_id = public.vat_rate_id_by_label(p_workspace_id, v_row->>'vat_rate')$a$,
    $a$vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)$a$, 4,
    'the updated rows'' VAT rate');
  v_def := pg_temp.anchor_n(v_def,
    $a$public.vat_rate_id_by_label(p_workspace_id, v_row->>'vat_rate')$a$,
    $a$public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate')$a$, 4,
    'the new rows'' VAT rate');
  v_def := pg_temp.anchor_n(v_def,
    $a$public.vat_rate_id_by_label(p_workspace_id, v_ws->>'subscription_vat_rate')$a$,
    $a$public.import_vat_rate_id(p_workspace_id, v_ws->>'subscription_vat_rate', w.subscription_vat_rate_id)$a$, 1,
    'the subscription''s VAT rate');
  execute v_def;
end
$import$;

select public.set_deskilo_schema_version(1035);
