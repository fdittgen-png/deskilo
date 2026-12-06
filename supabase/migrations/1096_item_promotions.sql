-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three empty columns on the items; the feature registry and the template fields gain a row; the builtin template and
-- the setup levels name the feature; the till's pricing, its lines, its offline bound, a board's keys, an item's unit
-- price and the price tag read take the promotion)

-- #4681: an item may carry a promotional price with dates. While the feature `promotions` is on and the business's own
-- date (its time zone) is within them, the till charges it, an item's unit price is it, and the price tag shows it with
-- the regular price beside it. A receipt line and an invoice line keep the price they charged: nothing here touches a
-- line once it is written. An open end is no limit on that side.

-- ── 1. the feature (promotions, under the catalogue, off by default) ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('promotions', 'services', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 2. the promotion on the item ──
alter table public.services
  add column promo_price_cents integer,
  add column promo_from date,
  add column promo_until date;
-- audience: all row readers (a promotion is a price, read wherever the item's price is)
alter table public.services add constraint services_promo_check check (
  (promo_price_cents is null and promo_from is null and promo_until is null)
  or (promo_price_cents > 0 and promo_price_cents < price_cents
      and (promo_from is null or promo_until is null or promo_until >= promo_from)));

-- the promotional price of an item today, or null: the feature on, a price set, the business's own date within the dates
create or replace function public.item_promo_price(p_item public.services)
returns integer language sql stable security definer set search_path = public as $fn$
  select p_item.promo_price_cents
   where p_item.promo_price_cents is not null
     and public.feature_effective(p_item.workspace_id, 'promotions')
     and (p_item.promo_from is null or p_item.promo_from <= public.workspace_today(p_item.workspace_id))
     and (p_item.promo_until is null or public.workspace_today(p_item.workspace_id) <= p_item.promo_until)
$fn$;
revoke execute on function public.item_promo_price(public.services) from public, anon, authenticated;

-- a house in another currency never takes an amount of the head as a bare number: the promotional price is fenced like
-- the price. The configuration a house is born with carries no promotion (export_workspace_configuration names the
-- price, not the promotion), so a house starts with none of its own.
-- restates 0992 (organisation_house_fenced_amounts, its live definition at 1092): promo_price_cents beside price_cents
create or replace function public.organisation_house_fenced_amounts()
returns jsonb language sql immutable set search_path = public as $fn$
  select '{"services": ["price_cents", "default_sale_price_cents", "promo_price_cents"],
           "packages": ["price_cents"],
           "validation_policies": ["min_amount_cents"],
           "closure_days": []}'::jsonb
$fn$;
revoke execute on function public.organisation_house_fenced_amounts() from public, anon;
grant execute on function public.organisation_house_fenced_amounts() to authenticated;

-- ── 3. the till prices an item at its price of the day ──
-- the list price is the promotion while it runs (counter_line_prices, its live definition at 1092)
-- restates 1057: 5 of 175 lines change
create or replace function public.counter_line_prices(p_workspace_id uuid, p_kind text, p_lines jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  e jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item public.services;
  v_item_id uuid;
  v_item_price bigint;   -- #4681: the price the item sells at today: its promotion while it runs, else its own
  v_digits int := public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  v_scale numeric;
  v_list numeric;
  v_price numeric;
  v_base numeric;
  v_pct numeric;
  v_max int := coalesce((public.setting_value(p_workspace_id, 'counter.max_discount_percent') #>> '{}')::int, 0);
  v_tolerance int := coalesce((public.setting_value(p_workspace_id, 'counter.offline_price_tolerance_percent') #>> '{}')::int, 0);
  v_reason text;
  v_reason_code text;
  v_approval uuid;
  v_by uuid;
  v_at timestamptz;
  v_given numeric;
  v_qty numeric;
  v_asked bigint;
  v_used jsonb := '{}'::jsonb;
  -- the offline tolerance holds only for the server's own sync (0944), which marks its transaction; a body's word is not enough
  v_offline boolean := p_kind = 'offline_till' and coalesce(current_setting('deskilo.counter_offline_sync', true), '') = 'on';
begin
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' then
    return p_lines;   -- counter_lines_of names what is missing
  end if;
  v_scale := 10::numeric ^ coalesce(v_digits, 2);
  for e in select value from jsonb_array_elements(p_lines) loop
    if jsonb_typeof(e) <> 'object' then
      v_out := v_out || jsonb_build_array(e);
      continue;
    end if;
    -- #4575: who approved a discount above the limit, and when, is the server's word; the body names only the approval
    e := e - 'discount_approved_by' - 'discount_approved_at';
    begin v_approval := nullif(e ->> 'discount_approval_id', '')::uuid; exception when invalid_text_representation then v_approval := null; end;
    e := e - 'discount_approval_id';
    v_by := null;
    v_at := null;
    e := e - 'age_confirmed_by';   -- #4573: who confirmed an age is the server's word, never the body's
    v_item := null;
    -- #4537: the coded reason sent is kept only where the price changed, below
    v_reason_code := nullif(btrim(coalesce(e ->> 'price_reason_code', '')), '');
    e := e - 'price_reason_code';
    begin v_item_id := nullif(e ->> 'item_id', '')::uuid; exception when invalid_text_representation then v_item_id := null; end;
    if v_item_id is not null then
      select * into v_item from public.services s where s.id = v_item_id and s.workspace_id = p_workspace_id and s.active;
    end if;
    v_item_price := case when v_item.id is not null then coalesce(public.item_promo_price(v_item), v_item.price_cents) end;
    v_list := case when v_item.id is not null then v_item_price::numeric / v_scale end;
    -- #4574: a weighed item sold by price -- the amount asked gives the exact weight at the item's own price, the one
    -- computation the till makes too; the body's quantity is never the word
    if (e -> 'asked_minor') is not null then
      v_asked := case when (e ->> 'asked_minor') ~ '^[0-9]{1,15}$' then (e ->> 'asked_minor')::bigint end;
      if v_asked is null or v_asked <= 0 then
        perform public.refuse('DKL02', '{"reason": "asked_amount"}'::jsonb, 'an amount asked is above zero');
      end if;
      if v_item.id is null or not coalesce(public.sold_by_weight_in_force(v_item), false) or e ->> 'returned' = 'true'
         or coalesce(e ->> 'unit_price', '') <> '' or coalesce(e ->> 'discount_percent', '') <> '' then
        perform public.refuse('DKL02', '{"reason": "asked_item"}'::jsonb, 'only a weighed item is sold by price, at its own price');
      end if;
      v_qty := public.counter_quantity_for_amount(v_item_price, v_asked)::numeric;
      if v_qty is null then
        perform public.refuse('DKL02', '{"reason": "asked_amount"}'::jsonb, 'this item has no price to sell it by');
      end if;
      e := e || jsonb_build_object('quantity', trim_scale(v_qty)::text, 'asked_minor', v_asked::text);
    end if;
    -- #4478: a returned deposit is money leaving the sale: the right to change a price, never offline; its price is the
    -- deposit item's, and counter_lines_of refuses any other
    if e ->> 'returned' = 'true' then
      if v_offline or p_kind = 'offline_till' then
        perform public.refuse('DKL02', '{"reason": "deposit_return_offline"}'::jsonb, 'a deposit is not returned offline');
      end if;
      if not public.has_permission(p_workspace_id, 'overrideTillPrice') then
        perform public.refuse('DKN01', '{"reason": "deposit_return"}'::jsonb, 'not allowed to return a deposit at the till');
      end if;
      v_out := v_out || jsonb_build_array(e);
      continue;
    end if;
    if coalesce(e ->> 'discount_percent', '') <> '' then
      if coalesce(e ->> 'unit_price', '') <> '' then
        perform public.refuse('DKL02', '{"reason": "price_and_discount"}'::jsonb, 'a till line takes a discount or a price, not both');
      end if;
      if v_list is null then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
      end if;
      if (e ->> 'discount_percent') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
      end if;
      v_pct := (e ->> 'discount_percent')::numeric;
      if v_pct <= 0 or v_pct > 100 then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
      end if;
      if v_pct > v_max then
        -- #4575: above the limit, someone who holds approveCounterDiscounts gives it: the cashier who does, or a supervisor
        -- at the till with their PIN (counter_discount_approve_v1) for this receipt, this item and at most this percent
        if public.has_permission(p_workspace_id, 'approveCounterDiscounts') then
          select m.id into v_by from public.members m
           where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
          v_at := now();
        elsif v_approval is not null then
          select a.approver_member_id, a.decided_at, a.quantity into v_by, v_at, v_given
            from public.counter_discount_approvals a
           where a.id = v_approval and a.workspace_id = p_workspace_id and a.outcome = 'approved'
             and a.receipt_id::text = coalesce(nullif(current_setting('deskilo.counter_receipt', true), ''), '-')
             and a.item_id = v_item.id and a.discount_percent >= v_pct;
          -- and for the quantity it was given for, once across the sale's lines
          begin
            v_qty := coalesce(nullif(e ->> 'quantity', ''), '1')::numeric;
          exception when invalid_text_representation or numeric_value_out_of_range then
            v_qty := null;
          end;
          v_qty := v_qty + coalesce((v_used ->> v_approval::text)::numeric, 0);
          if v_by is not null and (v_qty is null or v_qty > v_given) then
            v_by := null;
          elsif v_by is not null then
            v_used := v_used || jsonb_build_object(v_approval::text, v_qty);
          end if;
        end if;
        if v_by is null then
          perform public.refuse('DKN01', jsonb_build_object('reason', 'discount_limit', 'max', v_max), 'this discount is beyond what the business allows');
        end if;
        e := e || jsonb_build_object('discount_approved_by', v_by, 'discount_approved_at', v_at);
      end if;
      e := e || jsonb_build_object(
        'unit_price', trim_scale(round(v_item_price * (100 - v_pct) / 100) / v_scale)::text,
        'base_quantity', '1',
        'list_price', trim_scale(v_list)::text);
    else
      -- the price one base unit sells at: the one sent, or the item's, over the base quantity sent (absent reads 1)
      begin
        v_base := coalesce(nullif(e ->> 'base_quantity', ''), '1')::numeric;
        v_price := case when v_base > 0 then coalesce(nullif(e ->> 'unit_price', '')::numeric, v_list) / v_base end;
      exception when invalid_text_representation or numeric_value_out_of_range or division_by_zero then
        v_price := null;   -- counter_lines_of refuses a price or a base quantity it cannot read
      end;
      if v_price is not null and (v_list is null or v_price <> v_list) then
        if v_offline and v_list is not null and v_list > 0 and abs(v_price - v_list) * 100 <= v_tolerance * v_list then
          null;   -- the offline till sold at the price it held, within the business's tolerance
        else
          if not public.has_permission(p_workspace_id, 'overrideTillPrice') then
            perform public.refuse('DKN01', '{"reason": "price"}'::jsonb, 'not allowed to change a price at the till');
          end if;
          -- an item's price changed says why; a line without an item has no price to change, only its own
          v_reason := btrim(coalesce(e ->> 'price_reason', ''));
          -- #4537: a coded reason of the business, active for a changed price; its name stands for words not typed
          if v_reason_code is not null then
            if not public.counter_cash_reason_active(p_workspace_id, v_reason_code, 'price_override') then
              perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
            end if;
            if v_reason = '' then
              v_reason := coalesce((select r.name from public.counter_cash_reasons r
                                     where r.workspace_id = p_workspace_id and r.code = v_reason_code), v_reason_code);
            end if;
            e := e || jsonb_build_object('price_reason_code', v_reason_code);
          end if;
          if v_list is not null and char_length(v_reason) not between 1 and 200 then
            perform public.refuse('DKL02', '{"reason": "price_reason"}'::jsonb, 'a changed price needs its reason');
          end if;
          if v_reason <> '' then e := e || jsonb_build_object('price_reason', left(v_reason, 200)); end if;
        end if;
      end if;
      if v_list is not null then
        e := e || jsonb_build_object('list_price', trim_scale(v_list)::text);
      end if;
    end if;
    v_out := v_out || jsonb_build_array(e);
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.counter_line_prices(uuid, text, jsonb) from public, anon, authenticated;

-- restates 0992 (item_unit_price, its live definition at 1092): the item's own unit, and a unit converted from it, take
-- the promotion while it runs
create or replace function public.item_unit_price(p_workspace_id uuid, p_item_id uuid, p_unit text)
returns bigint language plpgsql stable security definer set search_path = public as $fn$
declare
  v_price bigint;
  v_inventory text;
  v_own bigint;
  v_num bigint;
  v_den bigint;
begin
  -- #4681: the item's price of the day -- its promotion while it runs; a unit with a price of its own keeps it
  select coalesce(public.item_promo_price(s), s.price_cents), s.inventory_unit into v_price, v_inventory
    from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_inventory is null then
    raise exception 'unknown item' using errcode = 'DKG04';
  end if;
  if btrim(coalesce(p_unit, '')) = '' or p_unit = v_inventory then
    return v_price;
  end if;
  select i.price_cents into v_own from public.item_units i where i.item_id = p_item_id and i.unit = p_unit;
  if v_own is not null then
    return v_own;
  end if;
  select g.sale_price into v_own from public.item_group_unit_values(p_item_id) g where g.sale_unit = p_unit;
  if v_own is not null then
    return v_own;
  end if;
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_unit, v_inventory) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_unit, v_inventory using errcode = 'DKG02';
  end if;
  return round(v_price::numeric * v_num / v_den)::bigint;
end;
$fn$;
revoke execute on function public.item_unit_price(uuid, uuid, text) from public, anon, authenticated;

-- a line without a price takes the item's price of the day (counter_lines_of, its live definition at 1092)
-- restates 1053: 2 of 160 lines change
CREATE OR REPLACE FUNCTION public.counter_lines_of(p_workspace_id uuid, p_lines jsonb, p_currency text, p_basis text, p_tax_point date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_idx int := 0;
  v_missing text[] := '{}';
  v_out jsonb;
  v_in jsonb;
  v_item public.services;
  v_item_id uuid;
  v_digits int := public.currency_minor_digits(p_currency);
  v_rows jsonb := '[]'::jsonb;
  v_net bigint := 0;
  v_tax bigint := 0;
  v_gross bigint := 0;
  v_sold bigint := 0;
  v_ret boolean;
  v_line jsonb;
  v_g bigint;
  v_age int;
  v_by uuid := (select m.id from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
begin
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 200 then
    return jsonb_build_object('lines', '[]'::jsonb, 'missing', jsonb_build_array('lines'), 'totals', null);
  end if;
  for e in select value from jsonb_array_elements(p_lines) loop
    v_idx := v_idx + 1;
    v_in := e;
    if jsonb_typeof(v_in) <> 'object' then
      v_missing := v_missing || ('line_' || v_idx);
      continue;
    end if;
    v_item := null;
    v_age := null;
    v_ret := v_in ->> 'returned' = 'true';
    begin v_item_id := nullif(v_in ->> 'item_id', '')::uuid; exception when invalid_text_representation then v_item_id := null; v_missing := v_missing || ('line_' || v_idx || '_item'); continue; end;
    -- #4185: a variant is one of the line's own item's variants in this business, never another item's or another
    -- business's
    if coalesce(v_in ->> 'variant_id', '') <> '' and not exists (
         select 1 from public.item_variants v
          where v.workspace_id = p_workspace_id and v.item_id = v_item_id and v.id::text = v_in ->> 'variant_id') then
      v_missing := v_missing || ('line_' || v_idx || '_variant');
      continue;
    end if;
    if v_item_id is not null then
      select * into v_item from public.services s where s.id = v_item_id and s.workspace_id = p_workspace_id and s.active;
      if v_item.id is null then
        v_missing := v_missing || ('line_' || v_idx || '_item');
        continue;
      end if;
      -- #4573: an item with a minimum age is sold only with the customer's age confirmed at the till for at least that
      -- age; the line freezes the age checked and the member who checked it. A deposit brought back asks for no age.
      if public.min_age_in_force(v_item) is not null and v_ret is not true then
        if coalesce(v_in ->> 'age_confirmed', '') !~ '^[0-9]{1,3}$' or (v_in ->> 'age_confirmed')::int < public.min_age_in_force(v_item) then
          v_missing := v_missing || ('line_' || v_idx || '_age');
          continue;
        end if;
        v_age := public.min_age_in_force(v_item);
        -- the member who confirmed it is the one who drafted the line, kept in its input; the finalize reads it back
        if coalesce(v_in ->> 'age_confirmed_by', '') = '' then v_in := v_in || jsonb_build_object('age_confirmed_by', v_by); end if;
      end if;
      -- #4478: a returned deposit is a deposit item the business sells with an item or a group, at its own price, never
      -- a tracked one (the till cannot name its lot or tag); the server decides it, never the client's word
      if v_ret then
        if not exists (select 1 from public.services s where s.workspace_id = p_workspace_id and s.active and s.deposit_item_id = v_item.id)
           and not exists (select 1 from public.item_groups g where g.workspace_id = p_workspace_id and g.deposit_item_id = v_item.id) then
          v_missing := v_missing || ('line_' || v_idx || '_returned');
          continue;
        end if;
        -- its price is the deposit item's: the one this function filled in, read again by the finalize, and no other
        if (coalesce(e ->> 'unit_price', '') <> '' and e ->> 'unit_price' <> trim_scale(coalesce(public.item_promo_price(v_item), v_item.price_cents)::numeric / (10::numeric ^ v_digits))::text)
           or coalesce(e ->> 'discount_percent', '') <> '' or coalesce(e ->> 'price_reason', '') <> '' then
          v_missing := v_missing || ('line_' || v_idx || '_returned_price');
          continue;
        end if;
        if coalesce(nullif(v_item.tracking, ''), (select g.tracking from public.item_groups g where g.id = v_item.group_id), 'none') <> 'none'
           or coalesce(v_item.tag_mode, 'none') not in ('', 'none') then
          v_missing := v_missing || ('line_' || v_idx || '_returned_tracked');
          continue;
        end if;
        -- only the item, its quantity and the line's own id come from the body: the deposit's price, unit, base quantity,
        -- rate and supply are the item's, filled below as for any line, so nothing sent can enlarge what is handed back
        v_in := jsonb_strip_nulls(jsonb_build_object('item_id', v_in -> 'item_id', 'quantity', v_in -> 'quantity', 'returned', true,
                                                     'line_id', v_in -> 'line_id'));
      elsif v_in ->> 'kind' = 'deposit_return' then
        v_missing := v_missing || ('line_' || v_idx || '_kind');
        continue;
      end if;
      if coalesce(v_in ->> 'description', '') = '' then v_in := v_in || jsonb_build_object('description', v_item.name); end if;
      if coalesce(v_in ->> 'unit_price', '') = '' then
        if p_basis <> 'gross' then
          v_missing := v_missing || ('line_' || v_idx || '_unit_price');
          continue;
        end if;
        v_in := v_in || jsonb_build_object('unit_price', trim_scale(coalesce(public.item_promo_price(v_item), v_item.price_cents)::numeric / (10::numeric ^ v_digits))::text);
      end if;
      if (v_in -> 'unit') is null then
        v_in := v_in || jsonb_build_object('unit', jsonb_build_object('code', v_item.inventory_unit, 'label', v_item.inventory_unit,
                                                                      'un_ece_code', case when v_item.inventory_unit = 'piece' then 'C62' else '' end));
      end if;
      -- a stockable item is goods, and only goods: it is never frozen as a service while its stock stays untouched
      if v_item.stockable and coalesce(v_in ->> 'supply', '') not in ('', 'goods') then
        v_missing := v_missing || ('line_' || v_idx || '_supply');
        continue;
      end if;
      if coalesce(v_in ->> 'supply', '') = '' then
        v_in := v_in || jsonb_build_object('supply', case when v_item.stockable then 'goods' else 'general' end);
      end if;
    end if;
    if v_ret and v_item.id is null then
      v_missing := v_missing || ('line_' || v_idx || '_returned');
      continue;
    end if;
    if v_in ->> 'supply' = 'goods' and (v_item.id is null or not v_item.stockable) then
      v_missing := v_missing || ('line_' || v_idx || '_item');
      continue;
    end if;
    if coalesce(v_in ->> 'line_id', '') = '' then v_in := v_in || jsonb_build_object('line_id', gen_random_uuid()); end if;
    v_in := v_in || jsonb_build_object('basis', p_basis);
    v_out := public.counter_line_compute(p_workspace_id, v_in, v_idx, p_currency, p_tax_point);
    if jsonb_array_length(v_out -> 'missing') > 0 then
      v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
      continue;
    end if;
    v_line := v_out -> 'line';
    -- #4478: a returned deposit is computed as the sale of the same deposit, then every amount it carries is negated: it
    -- is exactly the opposite of that sale, and the finalize recomputes the same
    if v_ret then
      v_line := jsonb_set(jsonb_set(jsonb_set(jsonb_set(v_line,
        '{commercial,amounts,net_minor}', to_jsonb((-(v_line #>> '{commercial,amounts,net_minor}')::bigint)::text)),
        '{commercial,amounts,tax_minor}', to_jsonb((-(v_line #>> '{commercial,amounts,tax_minor}')::bigint)::text)),
        '{commercial,amounts,gross_minor}', to_jsonb((-(v_line #>> '{commercial,amounts,gross_minor}')::bigint)::text)),
        '{amount_cents}', to_jsonb(-(v_line ->> 'amount_cents')::bigint))
        || jsonb_build_object('kind', 'deposit_return', 'returned', true);
    end if;
    if v_age is not null then
      v_line := v_line || jsonb_build_object('age_confirmed', jsonb_build_object('min_age', v_age, 'by', v_in -> 'age_confirmed_by'));
    end if;
    v_g := (v_line #>> '{commercial,amounts,gross_minor}')::bigint;
    if abs(v_g) > 2000000000 then
      v_missing := v_missing || ('line_' || v_idx || '_amount');
      continue;
    end if;
    v_rows := v_rows || jsonb_build_array(jsonb_build_object('input', v_in, 'line', v_line, 'item_id', v_item_id,
                                                              'variant_id', nullif(v_in ->> 'variant_id', '')));
    v_net := v_net + (v_line #>> '{commercial,amounts,net_minor}')::bigint;
    v_tax := v_tax + (v_line #>> '{commercial,amounts,tax_minor}')::bigint;
    v_gross := v_gross + v_g;
    if v_g > 0 then v_sold := v_sold + v_g; end if;
  end loop;
  -- the cap holds on what is sold, not on what is left once the returns are taken off
  if v_sold > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;
  return jsonb_build_object('lines', v_rows, 'missing', to_jsonb(v_missing),
    'totals', jsonb_build_object('net_minor', v_net::text, 'tax_minor', v_tax::text, 'gross_minor', v_gross::text, 'currency', p_currency));
end;
$function$;
revoke execute on function public.counter_lines_of(uuid, jsonb, text, text, date) from public, anon, authenticated;

-- restates 0944 (counter_offline_body_total, its live definition at 1092): an offline line is bounded by the price of the day
CREATE OR REPLACE FUNCTION public.counter_offline_body_total(p_workspace_id uuid, p_body jsonb, p_digits integer)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l jsonb;
  v_sum bigint := 0;
  v_qty numeric;
  v_unit numeric;
  v_base numeric;
  v_item public.services;
begin
  if coalesce(jsonb_typeof(p_body -> 'lines'), '') <> 'array' then
    return null;
  end if;
  for l in select value from jsonb_array_elements(p_body -> 'lines') loop
    if jsonb_typeof(l) <> 'object' then
      return null;
    end if;
    begin
      v_qty := (l ->> 'quantity')::numeric;
      if v_qty is null or v_qty <= 0 then
        return null;
      end if;
      if coalesce(l ->> 'unit_price', '') <> '' then
        -- read as the price check reads it: per base quantity, which must be a positive decimal; another reading of the
        -- same line could raise the bound past what the check allowed
        v_base := coalesce(nullif(l ->> 'base_quantity', ''), '1')::numeric;
        if v_base is null or v_base <= 0 then
          return null;
        end if;
        v_unit := (l ->> 'unit_price')::numeric / v_base * (10::numeric ^ p_digits);
      else
        select * into v_item from public.services s where s.id = (l ->> 'item_id')::uuid and s.workspace_id = p_workspace_id;
        if v_item.id is null then
          return null;
        end if;
        v_unit := coalesce(public.item_promo_price(v_item), v_item.price_cents);   -- #4681: its price of the day
      end if;
      v_sum := v_sum + round(v_unit * v_qty)::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range or division_by_zero then
      return null;
    end;
  end loop;
  return v_sum;
end;
$function$;
revoke execute on function public.counter_offline_body_total(uuid, jsonb, int) from public, anon, authenticated;

-- restates 1024 (counter_board_catalogue_v1, its live definition at 1092): a board's keys show the price of the day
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
  -- a layout with nothing to sell is no layout for the board: the generated keys stand
  if v_layout is not null
     and not jsonb_path_exists(v_layout, '$.pages[*].grids.*.cells[*] ? (@.kind == "item_key" || @.kind == "category_key")') then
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
                 and (v_ids is null or s.id = any (v_ids))
               order by s.sort_order nulls last, s.name, s.id
               limit case when v_ids is null then v_max else 64 end) s), '[]'::jsonb));
end;
$function$;
revoke execute on function public.counter_board_catalogue_v1(uuid, uuid, int) from public, anon;
grant execute on function public.counter_board_catalogue_v1(uuid, uuid, int) to authenticated;

-- ── 4. the price tag shows the promotion and the regular price ──
-- restates 1089 (till_terminal_tag_v1, its live definition at 1089)
create or replace function public.till_terminal_tag_v1(p_device_id uuid, p_secret text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_row public.till_terminals;
  v_item jsonb;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  select * into v_row from public.till_terminals t
   where t.device_id = p_device_id
     and t.secret_hash = encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex')
   order by (t.status = 'paired') desc, t.claimed_at desc
   limit 1;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  elsif v_row.status = 'revoked' then
    return jsonb_build_object('ok', false, 'reason', 'device_revoked');
  elsif v_row.status <> 'paired' then
    return jsonb_build_object('ok', false, 'reason', 'pair_pending');
  elsif not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  elsif v_row.purpose <> 'price_tag' then
    return jsonb_build_object('ok', false, 'reason', 'purpose_till');
  end if;
  update public.till_terminals set last_seen_at = now() where id = v_row.id;
  -- #4681: while a promotion runs the tag shows its price, and the regular price beside it, struck through
  select jsonb_build_object('name', s.name, 'price_minor', coalesce(public.item_promo_price(s), s.price_cents),
                            'currency', w.currency_code)
         || case when public.item_promo_price(s) is not null then jsonb_build_object('regular_minor', s.price_cents)
                 else '{}'::jsonb end
    into v_item
    from public.services s
    join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = v_row.workspace_id and s.id = v_row.tag_item_id and s.active and s.sellable;
  return jsonb_build_object('ok', true, 'item', v_item);
end;
$fn$;
revoke execute on function public.till_terminal_tag_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_tag_v1(uuid, text) to service_role;

-- ── 5. the builtin association template writes the feature flags: it names every feature of the tree, promotions among them
-- (dart run tool/build_builtin_templates.dart)
-- restates 1088
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the template field of the new feature
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.promotions', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.services"],"process":"membershipCommerce"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the setup levels name promotions beside the catalogue (dart run tool/build_setup_steps.dart)
-- restates 1088
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1096);
