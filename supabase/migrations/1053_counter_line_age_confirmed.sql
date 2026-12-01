-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: breaks age-restricted till lines from apps below 1053; floor unchanged
--
-- #4573 -- the customer's age confirmed at the till is kept on the receipt line. A line of an item with a minimum age
-- carries the age the cashier confirmed; without it, or below the item's minimum, the line is refused (DKL02
-- `line_N_age`) before anything is written or numbered. The accepted line freezes `age_confirmed`: the minimum age and
-- the member who confirmed it.
--
--   counter_lines_of   restated whole from 1052 (its newest definition), the age check added after the item is read
--                      and the fact added to the computed line, nothing else changed

-- restates 1052: 15 of 154 lines change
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
      if v_item.min_age is not null and v_ret is not true then
        if coalesce(v_in ->> 'age_confirmed', '') !~ '^[0-9]{1,3}$' or (v_in ->> 'age_confirmed')::int < v_item.min_age then
          v_missing := v_missing || ('line_' || v_idx || '_age');
          continue;
        end if;
        v_age := v_item.min_age;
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
      v_line := v_line || jsonb_build_object('age_confirmed', jsonb_build_object('min_age', v_age, 'by', v_by));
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
