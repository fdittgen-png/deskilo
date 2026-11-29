-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a group parameter changes kind; items that only mirrored their group's sale VAT now follow it; the effective values in force are unchanged)
--
-- #4479 -- an item group carries the tax its items are SOLD under and BOUGHT under, and the unit they are RECEIVED in. All three are followed
-- live, as the group's units are (0992): an item with no value of its own reads the group's current one (its sub-group's first, then its
-- group's); a change of the group reaches every such item the moment it is saved and never an item that keeps its own; an item sets its own
-- or goes back to the group's with `item_override_save_v1`, which records it in the history.
--   * The sale VAT default is the group's existing `vat_rate_id` parameter, which keeps its name: it changes from `stored` (copied into each
--     item and kept in sync) to `item` (read live). No old name is kept for older clients, so nothing here is a compatibility mapping to
--     drop later. An item that only mirrored its group's rate (no own mark in `group_overrides`, the same rate as the group chain gives) now
--     holds none and follows the group; an item with its own mark, or a rate other than its group's, keeps its rate as its own value. The
--     rate in force is the same for every item before and after.
--   * `default_purchase_vat_rate_id`: the VAT an item is bought under (an input tax rate picked by id from the business's rates).
--   * `default_receive_unit` with its factor: the unit goods are counted in on receipt; where a group names none, receipts keep the order
--     line's unit as before. `unit_factor` converts it like the group's purchase and sale units.
--   * `item_rate_in_force(workspace, item, param)`: the rate an item is under, its own else its group's, for the producers that resolve a
--     rate on the server; the till's receipt producer reads the sale rate through it.
-- Expense input tax keeps its own treatment (0994). Anchored patches of the live definitions, each asserted once.

create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text language plpgsql as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1015: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- audience: all row readers (a group's tax and receive unit are as readable as its other units)
alter table public.item_groups
  add column default_purchase_vat_rate_id uuid references public.vat_rates (id),
  add column default_receive_unit text check (char_length(btrim(default_receive_unit)) between 1 and 30),
  add column default_receive_factor_num bigint check (default_receive_factor_num > 0),
  add column default_receive_factor_den bigint check (default_receive_factor_den > 0),
  add constraint item_groups_receive_factor_pair check ((default_receive_factor_num is null) = (default_receive_factor_den is null)),
  add constraint item_groups_receive_factor_unit check (default_receive_unit is not null or default_receive_factor_num is null);
-- audience: all row readers (an item's own tax and unit are read with the item)
alter table public.services
  add column default_purchase_vat_rate_id uuid references public.vat_rates (id),
  add column default_receive_unit text check (char_length(btrim(default_receive_unit)) between 1 and 30),
  add column default_receive_factor_num bigint check (default_receive_factor_num > 0),
  add column default_receive_factor_den bigint check (default_receive_factor_den > 0),
  add constraint services_receive_factor_pair check ((default_receive_factor_num is null) = (default_receive_factor_den is null)),
  add constraint services_receive_factor_unit check (default_receive_unit is not null or default_receive_factor_num is null);

-- ── the tax and the receive unit of an item belong to its business and to the finances ──────────────────────────────
-- The service editor writes `services` directly, so the columns are guarded where they are written: the rates an item names (its sale rate
-- and its purchase rate) are rates of ITS business, and the purchase rate and the receive unit, which are what an item costs, change only
-- for someone who sees the finances (the override command holds that gate too). The group functions write `item_groups`, which no member
-- writes directly.
-- the levels of a group, its own first then its parent's, as `item_chain_pick` reads them
create or replace function public.item_group_levels(p_group_id uuid)
returns jsonb[] language sql stable security definer set search_path = public as $fn$
  select coalesce(array[to_jsonb(n)] || case when q.id is null then array[]::jsonb[] else array[to_jsonb(q)] end, array[]::jsonb[])
    from (select 1) one
    left join public.item_groups n on n.id = p_group_id
    left join public.item_groups q on q.id = n.parent_id
$fn$;
revoke execute on function public.item_group_levels(uuid) from public, anon, authenticated;

create or replace function public.services_tax_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_param text;
  v_costs boolean := false;
begin
  if new.vat_rate_id is not null and not exists (select 1 from public.vat_rates r where r.id = new.vat_rate_id and r.workspace_id = new.workspace_id) then
    perform public.stock_config_refuse('vat_rate_id', 'unknown_reference');
  end if;
  if new.default_purchase_vat_rate_id is not null
     and not exists (select 1 from public.vat_rates r where r.id = new.default_purchase_vat_rate_id and r.workspace_id = new.workspace_id) then
    perform public.stock_config_refuse('default_purchase_vat_rate_id', 'unknown_reference');
  end if;
  if auth.uid() is null or public.has_permission(new.workspace_id, 'viewFinances') then
    return new;
  end if;
  -- no finances: nothing that sets what the item costs, its own value or the one its group gives it
  if tg_op = 'INSERT' then
    v_costs := new.default_purchase_vat_rate_id is not null or new.default_receive_unit is not null
               or new.default_receive_factor_num is not null or new.default_receive_factor_den is not null;
  else
    v_costs := new.default_purchase_vat_rate_id is distinct from old.default_purchase_vat_rate_id
               or new.default_receive_unit is distinct from old.default_receive_unit
               or new.default_receive_factor_num is distinct from old.default_receive_factor_num
               or new.default_receive_factor_den is distinct from old.default_receive_factor_den;
  end if;
  if not v_costs and new.group_id is distinct from (case when tg_op = 'UPDATE' then old.group_id end) then
    foreach v_param in array array['default_purchase_vat_rate_id', 'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den'] loop
      if (to_jsonb(new) -> v_param) in ('null'::jsonb) or to_jsonb(new) -> v_param is null then
        if public.item_chain_pick(public.item_group_levels(case when tg_op = 'UPDATE' then old.group_id end), v_param)
           is distinct from public.item_chain_pick(public.item_group_levels(new.group_id), v_param) then
          v_costs := true;
        end if;
      end if;
    end loop;
  end if;
  if v_costs then
    raise exception 'not allowed to change what an item costs' using errcode = 'DKN01';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.services_tax_guard() from public, anon, authenticated;
create trigger services_tax_guard before insert or update on public.services
  for each row execute function public.services_tax_guard();

-- ── the catalogue of parameters ──────────────────────────────────────────────────────────────────────────────────────
do $catalogue$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.item_group_param_kind(text)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, $a$'inventory_unit', 'vat_rate_id', 'supply_class') then 'stored'$a$,
    $a$'inventory_unit', 'supply_class') then 'stored'$a$, 'the stored parameters');
  v_def := pg_temp.anchor_once(v_def, $a$                     'default_sale_price_cents', 'till_shows_stock') then 'item'$a$,
    $a$                     'default_sale_price_cents', 'till_shows_stock', 'vat_rate_id', 'default_purchase_vat_rate_id',
                     'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den') then 'item'$a$, 'the item parameters');
  execute v_def;

  v_def := pg_get_functiondef('public.item_group_params()'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, $a$'default_sale_price_cents'];$a$,
    $a$'default_sale_price_cents', 'default_purchase_vat_rate_id', 'default_receive_unit', 'default_receive_factor_num',
               'default_receive_factor_den'];$a$, 'the parameters');
  execute v_def;

  v_def := pg_get_functiondef('public.item_group_param_finance(text)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, $a$'default_sale_factor_den', 'default_sale_price_cents');$a$,
    $a$'default_sale_factor_den', 'default_sale_price_cents', 'default_purchase_vat_rate_id',
                     'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den');$a$, 'the finance parameters');
  execute v_def;

  v_def := pg_get_functiondef('public.item_group_check_value(uuid, text, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, $a$elsif p_param = 'default_sale_unit' and not exists ($a$,
    $a$elsif p_param in ('default_sale_unit', 'default_receive_unit') and not exists ($a$, 'the unit checks');
  v_def := pg_temp.anchor_once(v_def, $a$elsif p_param = 'vat_rate_id' and not exists ($a$,
    $a$elsif p_param in ('vat_rate_id', 'default_purchase_vat_rate_id') and not exists ($a$, 'the rate checks');
  execute v_def;

  v_def := pg_get_functiondef('public.item_group_save_core(uuid, uuid, uuid, uuid, integer, jsonb, jsonb, boolean)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def, $a$        default_sale_price_cents, till_shows_stock)
      values ($a$, $a$        default_sale_price_cents, till_shows_stock, default_purchase_vat_rate_id, default_receive_unit,
        default_receive_factor_num, default_receive_factor_den)
      values ($a$, 'the insert columns');
  v_def := pg_temp.anchor_once(v_def, $a$        v_new.default_sale_price_cents, v_new.till_shows_stock);$a$,
    $a$        v_new.default_sale_price_cents, v_new.till_shows_stock, v_new.default_purchase_vat_rate_id, v_new.default_receive_unit,
        v_new.default_receive_factor_num, v_new.default_receive_factor_den);$a$, 'the insert values');
  v_def := pg_temp.anchor_once(v_def, $a$default_sale_price_cents = v_new.default_sale_price_cents,
        till_shows_stock = v_new.till_shows_stock
       where id = v_new.id;$a$,
    $a$default_sale_price_cents = v_new.default_sale_price_cents,
        till_shows_stock = v_new.till_shows_stock,
        default_purchase_vat_rate_id = v_new.default_purchase_vat_rate_id, default_receive_unit = v_new.default_receive_unit,
        default_receive_factor_num = v_new.default_receive_factor_num, default_receive_factor_den = v_new.default_receive_factor_den
       where id = v_new.id;$a$, 'the update');
  execute v_def;
end
$catalogue$;

do $overrides$
declare
  v_def text := pg_get_functiondef('public.services_group_overrides()'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def, $a$'inventory_unit', 'vat_rate_id', 'supply_class']$a$, $a$'inventory_unit', 'supply_class']$a$, 'the stored columns');
  execute v_def;
end
$overrides$;

-- ── the sale VAT default is read live: an item that only mirrored its group's rate follows it ──────────────────────
update public.services s
   set vat_rate_id = null
  from public.item_groups n
  left join public.item_groups q on q.id = n.parent_id
 where n.id = s.group_id
   and not ('vat_rate_id' = any (s.group_overrides))
   and s.vat_rate_id is not null
   and s.vat_rate_id = coalesce(n.vat_rate_id, q.vat_rate_id);
update public.services set group_overrides = array_remove(group_overrides, 'vat_rate_id') where 'vat_rate_id' = any (group_overrides);

-- ── the rate an item is under, for the producers that resolve one on the server ───────────────────────────────────────
create or replace function public.item_rate_in_force(p_workspace_id uuid, p_item_id uuid, p_param text)
returns uuid language sql stable security definer set search_path = public as $fn$
  select r.id
    from public.services s
    join public.vat_rates r on r.workspace_id = s.workspace_id
     and r.id::text = nullif(public.item_effective_core(s.id) #>> array['parameters', p_param, 'value'], 'null')
   where s.id = p_item_id and s.workspace_id = p_workspace_id and p_param in ('vat_rate_id', 'default_purchase_vat_rate_id');
$fn$;
revoke execute on function public.item_rate_in_force(uuid, uuid, text) from public, anon, authenticated;

-- The rates in force for every item of a business that has one, own or its group's, in one call: what the composer and the order form
-- read to start a line (a member reads the services, so a member reads this).
create or replace function public.item_rates_in_force_v1(p_workspace_id uuid)
returns table (item_id uuid, vat_rate_id uuid, purchase_vat_rate_id uuid)
language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() then
    raise exception 'not allowed to read the rates of the items' using errcode = 'DKN01';
  end if;
  if not public.is_member_of(p_workspace_id) then
    raise exception 'not allowed to read the rates of the items' using errcode = 'DKN01';
  end if;
  return query
    select s.id, r.sale, r.purchase
      from public.services s
      left join public.item_groups n on n.id = s.group_id
      left join public.item_groups q on q.id = n.parent_id
      cross join lateral (select coalesce(s.vat_rate_id, n.vat_rate_id, q.vat_rate_id) as sale,
                                 coalesce(s.default_purchase_vat_rate_id, n.default_purchase_vat_rate_id, q.default_purchase_vat_rate_id) as purchase) r
     where s.workspace_id = p_workspace_id and (r.sale is not null or r.purchase is not null);
end;
$fn$;
revoke execute on function public.item_rates_in_force_v1(uuid) from public, anon;
grant execute on function public.item_rates_in_force_v1(uuid) to authenticated;

-- the till's receipt line reads the sale rate in force (its own, else its group's), then the business default
do $producer$
declare
  v_def text := pg_get_functiondef('public.counter_line_compute(uuid, jsonb, integer, text, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def,
    $a$(select s.vat_rate_id from public.services s where s.id = v_item and s.workspace_id = p_workspace_id),$a$,
    $a$public.item_rate_in_force(p_workspace_id, v_item, 'vat_rate_id'),$a$, 'the item rate');
  execute v_def;
end
$producer$;

-- ── the unit goods are received in ────────────────────────────────────────────────────────────────────────────────────
create or replace function public.item_group_receive_values(p_item_id uuid)
returns table (receive_unit text, receive_num bigint, receive_den bigint)
language sql stable security definer set search_path = public as $fn$
  select coalesce(s.default_receive_unit, n.default_receive_unit, q.default_receive_unit),
         coalesce(s.default_receive_factor_num, n.default_receive_factor_num, q.default_receive_factor_num),
         coalesce(s.default_receive_factor_den, n.default_receive_factor_den, q.default_receive_factor_den)
    from public.services s
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
   where s.id = p_item_id;
$fn$;
revoke execute on function public.item_group_receive_values(uuid) from public, anon, authenticated;

-- the one conversion rule knows the receive unit too: an item's own conversion first, then the sale, purchase or receive unit in force
do $factor$
declare
  v_def text := pg_get_functiondef('public.unit_factor(uuid, uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def, E'  g record;\nbegin', E'  g record;\n  r record;\nbegin', 'the declarations');
  v_def := pg_temp.anchor_once(v_def,
    $a$                            case when p_to = v_inventory then coalesce(g.purchase_den, 1) else g.purchase_num end;
        return;
      end if;
$a$,
    $a$                            case when p_to = v_inventory then coalesce(g.purchase_den, 1) else g.purchase_num end;
        return;
      end if;
      select * into r from public.item_group_receive_values(p_item_id);
      if r.receive_unit = v_unit and r.receive_num is not null then
        return query select case when p_to = v_inventory then r.receive_num else coalesce(r.receive_den, 1) end,
                            case when p_to = v_inventory then coalesce(r.receive_den, 1) else r.receive_num end;
        return;
      end if;
$a$, 'the receive unit');
  execute v_def;
end
$factor$;

-- the two readers of an item's sale VAT that took the column alone read the rate in force: an item that inherits its group's rate
-- keeps no column of its own, and its service charge and its goods line are taxed under the group's
do $readers$
declare
  v_def text := pg_get_functiondef('public.record_service_charge(uuid, uuid, uuid, integer, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def, $a$public.vat_rate_percent_at(v_service.vat_rate_id, current_date),$a$,
    $a$public.vat_rate_percent_at(coalesce(v_service.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_service.id, 'vat_rate_id')), current_date),$a$,
    'the service charge rate');
  execute v_def;

  v_def := pg_get_functiondef(to_regprocedure('public.standalone_invoice_goods_input(uuid, jsonb, integer, text, text, text)'));
  v_def := pg_temp.anchor_once(v_def, $a$if nullif(p_line ->> 'vat_rate_id', '') is null and v_item.vat_rate_id is not null then
    v_in := v_in || jsonb_build_object('vat_rate_id', v_item.vat_rate_id);$a$,
    $a$if nullif(p_line ->> 'vat_rate_id', '') is null
     and coalesce(v_item.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_item.id, 'vat_rate_id')) is not null then
    v_in := v_in || jsonb_build_object('vat_rate_id', coalesce(v_item.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_item.id, 'vat_rate_id')));$a$,
    'the goods line rate');
  execute v_def;
end
$readers$;

select public.set_deskilo_schema_version(1015);
