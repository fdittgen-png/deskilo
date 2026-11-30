-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (services_units_known restated with one more column; one trigger added on services; no column, no signature and no stored value changes)
--
-- #4539 -- an item's inventory unit and its VAT rate hold a value of the business's own list, whatever writes them.
--   * An item's inventory unit (services.inventory_unit) is an active unit of the business when it is set or changed, like its sale,
--     purchase and receive units: services_units_known() refuses another with DKG11 {"field": "inventory_unit", "reason": "unit_unknown"},
--     before the unit's reference answers. A unit an item already holds stays when the unit is archived later.
--   * An item's VAT rate (services.vat_rate_id) is an active rate of the same business when it is set or changed: vat_rate_in_business()
--     refuses another value with DKG11 {"field": "vat_rate_id", "reason": "vat_rate_unknown"}. A rate an item already holds stays when the
--     rate is retired later.
-- Every refusal carries DKG11, the code the commands give for the same value (pgTAP 637).

-- ── an item's inventory, sale, purchase and receive unit is an active unit of its business ──────────────────
-- restates 1035
create or replace function public.services_units_known()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_col text;
  v_unit text;
  v_new jsonb := to_jsonb(new);
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_moved boolean := tg_op = 'UPDATE' and new.workspace_id is distinct from old.workspace_id;
begin
  foreach v_col in array array['inventory_unit', 'default_sale_unit', 'default_purchase_unit', 'default_receive_unit'] loop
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
  before insert or update of inventory_unit, default_sale_unit, default_purchase_unit, default_receive_unit, workspace_id on public.services
  for each row execute function public.services_units_known();

-- ── an item's VAT rate is an active rate of its business ──────────────────────────────────────────────────
drop trigger if exists vat_rate_in_business on public.services;
create trigger vat_rate_in_business before insert or update of vat_rate_id, workspace_id on public.services
  for each row execute function public.vat_rate_in_business('vat_rate_id', 'workspace_id');

select public.set_deskilo_schema_version(1040);
