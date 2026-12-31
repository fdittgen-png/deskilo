-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_into_purchase_order(p_order interworkspace_orders, p_change_id uuid, p_terms jsonb, p_by uuid, p_request_id uuid, OUT refusal text, OUT detail jsonb)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_order public.purchase_orders;
  v_supplier uuid;
  v_before jsonb;
  v_matches jsonb := '{}';
  v_next int;
  v_first int;
  v_said text;
  v_line uuid;
  x record;
  k record;
begin
  detail := '{}';
  select * into v_order from public.purchase_orders o where o.id = p_order.purchase_order_id for update;
  refusal := case when v_order.id is null or v_order.state = 'cancelled' then 'cancelled' when v_order.state = 'received' then 'received'
                  when v_order.closed_at is not null then 'closed' when v_order.currency is distinct from p_terms ->> 'currency' then 'currency' end;
  if refusal is not null then return; end if;
  begin
    perform public.purchase_order_no_send_in_flight(v_order.id);
  exception when sqlstate '55000' then
    refusal := 'sending';
    return;
  end;
  select l.supplier_id into v_supplier from public.party_links l where l.id = p_order.party_link_id;
  v_before := public.interworkspace_purchase_terms(v_order);
  -- a number once used is not used again, so a bill knows its lines by them
  v_next := 1 + greatest((select max(l.line_no) from public.purchase_order_lines l where l.order_id = v_order.id),
    (select max(d.order_lines_to) from public.purchase_documents d where d.purchase_order_id = v_order.id));
  begin
    update public.interworkspace_changes c set applying_xact = pg_current_xact_id(), terms_before = v_before where c.id = p_change_id;
    perform set_config('deskilo.interworkspace_change', p_change_id::text, true);
    for x in select * from public.interworkspace_paired(p_order.line_matches, p_terms, v_before) loop
      if x.sale is null then
        delete from public.purchase_order_lines l where l.id = (x.purchase ->> 'id')::uuid;
        continue;
      end if;
      if x.purchase is not null and public.interworkspace_same_thing(p_order, x.sale, x.purchase) then
        -- the buyer's own words, item and rate stay, and a price with the VAT in it as long as the seller's is what it comes to before VAT
        v_line := (x.purchase ->> 'id')::uuid;
        update public.purchase_order_lines l set quantity = (x.sale ->> 'quantity')::numeric, price_gross = l.price_gross and (public.purchase_order_line_amounts(l, 1)).net = (x.sale ->> 'unit_price_cents')::bigint,
              unit_price_cents = case when l.price_gross and (public.purchase_order_line_amounts(l, 1)).net = (x.sale ->> 'unit_price_cents')::bigint then l.unit_price_cents else (x.sale ->> 'unit_price_cents')::bigint end
         where l.id = v_line and (l.quantity, (public.purchase_order_line_amounts(l, 1)).net) is distinct from ((x.sale ->> 'quantity')::numeric, (x.sale ->> 'unit_price_cents')::bigint);
      else
        select f.item_id, y.id as variant_id, u.known, -- a variant that is none of the buyer's stands in the text, for a person to choose
               left(public.interworkspace_line_text(case when y.id is null then public.interworkspace_variant_text(x.sale) else x.sale end, u.known), 500) as said, case when u.known then coalesce(x.sale #>> '{unit,code}', '') else '' end as unit,
               r.id as rate_id, r.percent into k
          from (select 1) one
          left join lateral public.interworkspace_line_item(p_order.buyer_workspace_id, v_supplier, p_order.items, x.sale) f on true
          left join public.item_variants y on y.id = f.variant_id and y.item_id = f.item_id and y.active
          left join public.services s on s.id = f.item_id
          left join public.vat_rates r on r.id = s.vat_rate_id and r.active
         cross join lateral (select public.unit_is_pickable(p_order.buyer_workspace_id, x.sale #>> '{unit,code}', f.item_id)
                                and public.unit_is_convertible(p_order.buyer_workspace_id, f.item_id, x.sale #>> '{unit,code}') as known) u;
        -- no code tells the item and only the variant is another one: the item stays, with its variant of that name; without
        -- one the variant is open, the text says what the seller wrote and the receipt asks
        if k.item_id is null and x.purchase is not null and (public.interworkspace_same_text(x.sale, x.purchase) or public.interworkspace_same_text(
             x.sale || jsonb_build_object('description', replace(x.sale ->> 'description', ' · ' || (x.sale ->> 'variant'), '')), x.purchase)) then
          v_line := (x.purchase ->> 'id')::uuid;
          update public.purchase_order_lines l set variant_id = n.variant, description = case when n.variant is null then k.said
                else left(public.interworkspace_line_text(x.sale, l.unit <> ''), 500) end,
              quantity = (x.sale ->> 'quantity')::numeric, price_gross = l.price_gross and (public.purchase_order_line_amounts(l, 1)).net = (x.sale ->> 'unit_price_cents')::bigint,
              unit_price_cents = case when l.price_gross and (public.purchase_order_line_amounts(l, 1)).net = (x.sale ->> 'unit_price_cents')::bigint then l.unit_price_cents else (x.sale ->> 'unit_price_cents')::bigint end
            from (select public.interworkspace_variant_named(w.service_id, x.sale ->> 'variant') as variant from public.purchase_order_lines w where w.id = v_line) n
           where l.id = v_line;
        elsif x.purchase is null then
          insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents, vat_rate_percent, vat_rate_id, variant_id)
          values (v_order.workspace_id, v_order.id, v_next, k.item_id, k.said, (x.sale ->> 'quantity')::numeric, k.unit, (x.sale ->> 'unit_price_cents')::bigint, k.percent, k.rate_id, k.variant_id)
          returning id into v_line;
          v_first := coalesce(v_first, v_next);
          v_next := v_next + 1;
        else
          v_line := (x.purchase ->> 'id')::uuid;
          update public.purchase_order_lines l set service_id = k.item_id, variant_id = k.variant_id, description = k.said, unit = k.unit, quantity = (x.sale ->> 'quantity')::numeric,
              unit_price_cents = (x.sale ->> 'unit_price_cents')::bigint, price_gross = false,
              vat_rate_id = case when k.rate_id is null then l.vat_rate_id else k.rate_id end, vat_rate_percent = coalesce(k.percent, l.vat_rate_percent)
           where l.id = v_line;
        end if;
      end if;
      v_matches := v_matches || jsonb_build_object(x.sale ->> 'id', v_line);
    end loop;
    update public.purchase_orders o set expected_on = (p_terms ->> 'wanted_on')::date, revision = o.revision + 1,
      state = case o.state when 'draft' then 'draft' else public.purchase_order_arrival_state(o.id) end where o.id = v_order.id returning * into v_order;
    update public.interworkspace_orders o set line_matches = v_matches where o.id = p_order.id;
    update public.interworkspace_changes c set state = 'applied', first_line = v_first, terms_after = public.interworkspace_purchase_terms(v_order),
      agreed_by = coalesce(c.agreed_by, p_by), agreed_at = coalesce(c.agreed_at, public.business_now(p_order.buyer_workspace_id)), answered_by = p_by, answered_at = public.business_now(p_order.buyer_workspace_id),
      answered_request_id = coalesce(p_request_id, c.answered_request_id) where c.id = p_change_id;
    perform set_config('deskilo.interworkspace_change', '', true);
    perform public.interworkspace_wish_follows(p_order.id, public.interworkspace_purchase_terms(v_order));
  exception
    when sqlstate 'DKQ19' then
      get stacked diagnostics v_said = pg_exception_detail;
      refusal := v_said::jsonb ->> 'reason';
      detail := v_said::jsonb - 'reason';
    -- a quantity or a price the order cannot hold: nothing the seller confirms is stopped by it
    when check_violation or sqlstate 'DKX12' then
      refusal := 'terms';
  end;
end;
$function$
