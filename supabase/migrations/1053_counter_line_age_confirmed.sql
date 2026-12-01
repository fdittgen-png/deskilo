-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: breaks age-restricted till lines from apps below 1053; floor unchanged
--
-- #4573 -- the customer's age confirmed at the till is kept on the receipt line. A line of an item with a minimum age
-- carries the age the cashier confirmed; without it, or below the item's minimum, the line is refused (DKL02
-- `line_N_age`) before anything is written or numbered. The accepted line freezes `age_confirmed`: the minimum age and
-- the member who confirmed it: the one who drafted the line, kept in the line's input, whoever finalizes it. The
-- minimum age is the one in force: the item's own, else its sub-group's, else its group's.
--
--   min_age_in_force     new: the minimum age in force for an item, as till_category_in_force (1019) reads a category
--   counter_line_prices  restated whole from its live definition (0973 patched by 1025, equal to supabase/schema/functions/), a
--                        line's age_confirmed_by taken out of the body: only the server writes it
--   counter_lines_of     restated whole from 1052 (its newest definition), the age check added after the item is read
--                        and the fact added to the computed line, nothing else changed

-- The minimum age [s] is sold from: its own, else its sub-group's, else its group's; null when none says. The reader runs
-- with the caller's rights: the groups are read through their own policies.
create or replace function public.min_age_in_force(s public.services)
returns int language sql stable security invoker set search_path = '' as $fn$
  select coalesce(s.min_age, n.min_age, q.min_age)
    from (select 1) one
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
$fn$;
revoke execute on function public.min_age_in_force(public.services) from public, anon;
grant execute on function public.min_age_in_force(public.services) to authenticated;

-- restates 0973: 4 of 115 lines change
-- (its live definition, 0973 patched by 1025; the body's age_confirmed_by taken out)
create or replace function public.counter_line_prices(p_workspace_id uuid, p_kind text, p_lines jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  e jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item public.services;
  v_item_id uuid;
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
    e := e - 'age_confirmed_by';   -- #4573: who confirmed an age is the server's word, never the body's
    v_item := null;
    -- #4537: the coded reason sent is kept only where the price changed, below
    v_reason_code := nullif(btrim(coalesce(e ->> 'price_reason_code', '')), '');
    e := e - 'price_reason_code';
    begin v_item_id := nullif(e ->> 'item_id', '')::uuid; exception when invalid_text_representation then v_item_id := null; end;
    if v_item_id is not null then
      select * into v_item from public.services s where s.id = v_item_id and s.workspace_id = p_workspace_id and s.active;
    end if;
    v_list := case when v_item.id is not null then v_item.price_cents::numeric / v_scale end;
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
        perform public.refuse('DKN01', jsonb_build_object('reason', 'discount_limit', 'max', v_max), 'this discount is beyond what the business allows');
      end if;
      e := e || jsonb_build_object(
        'unit_price', trim_scale(round(v_item.price_cents * (100 - v_pct) / 100) / v_scale)::text,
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

-- restates 1052: 20 of 156 lines change
create or replace function public.counter_lines_of(p_workspace_id uuid, p_lines jsonb, p_currency text, p_basis text, p_tax_point date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
        if (coalesce(e ->> 'unit_price', '') <> '' and e ->> 'unit_price' <> trim_scale(v_item.price_cents::numeric / (10::numeric ^ v_digits))::text)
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
        v_in := v_in || jsonb_build_object('unit_price', trim_scale(v_item.price_cents::numeric / (10::numeric ^ v_digits))::text);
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
$fn$;
revoke execute on function public.counter_lines_of(uuid, jsonb, text, text, date) from public, anon, authenticated;

select public.set_deskilo_schema_version(1053);
