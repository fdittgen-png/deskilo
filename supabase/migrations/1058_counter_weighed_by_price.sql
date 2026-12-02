-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4574 -- a weighed item sold by price: the cashier types the amount the customer asks for, and the exact weight is
-- worked out from the item's price.
--   * counter_quantity_for_amount(unit, asked)  the quantity of a unit price (minor units of one unit) that comes to the
--                                  amount asked: the fewest decimals (up to six) whose line comes to it exactly, else six;
--                                  the till computes the same (tillQuantityForAmount).
--   * sold_by_weight_in_force(item)  whether an item is weighed: its own word, else its sub-group's, else its group's.
--   * counter_line_prices          restated whole from 1055 (its newest definition): a line with asked_minor takes the
--                                  quantity its amount gives at the item's price; an amount not above zero, or one asked
--                                  of an item not weighed, at another price or brought back, is refused DKL02. The
--                                  amount asked stays in the line's frozen input.

-- The quantity [p_unit_minor] (minor units of one unit) sells at for [p_asked_minor]: the fewest decimals, up to six,
-- whose amount rounded half up is the one asked, else the six-decimal quantity (its amount within a minor unit, stated
-- by the till); null when either is not above zero.
create or replace function public.counter_quantity_for_amount(p_unit_minor numeric, p_asked_minor bigint)
returns text language plpgsql immutable set search_path = '' as $fn$
declare
  d int;
  q numeric;
begin
  if p_unit_minor is null or p_unit_minor <= 0 or p_asked_minor is null or p_asked_minor <= 0 then
    return null;
  end if;
  for d in 0..6 loop
    q := round(p_asked_minor::numeric / p_unit_minor, d);
    if q > 0 and round(p_unit_minor * q) = p_asked_minor then
      return trim_scale(q)::text;
    end if;
  end loop;
  return case when q > 0 then trim_scale(q)::text end;
end;
$fn$;
revoke execute on function public.counter_quantity_for_amount(numeric, bigint) from public, anon;
grant execute on function public.counter_quantity_for_amount(numeric, bigint) to authenticated;

-- Whether [s] is sold by weight: its own word, else its sub-group's, else its group's; null when none says. The reader
-- runs with the caller's rights: the groups are read through their own policies.
create or replace function public.sold_by_weight_in_force(s public.services)
returns boolean language sql stable security invoker set search_path = '' as $fn$
  select coalesce(s.sold_by_weight, n.sold_by_weight, q.sold_by_weight)
    from (select 1) one
    left join public.item_groups n on n.id = s.group_id
    left join public.item_groups q on q.id = n.parent_id
$fn$;
revoke execute on function public.sold_by_weight_in_force(public.services) from public, anon;
grant execute on function public.sold_by_weight_in_force(public.services) to authenticated;

-- restates 1055: 18 of 177 lines change
-- (its newest definition; the amount asked of a weighed item read into the quantity, nothing else changed)
create or replace function public.counter_line_prices(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    v_list := case when v_item.id is not null then v_item.price_cents::numeric / v_scale end;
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
      v_qty := public.counter_quantity_for_amount(v_item.price_cents, v_asked)::numeric;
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
$function$;
revoke execute on function public.counter_line_prices(uuid, text, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1058);
