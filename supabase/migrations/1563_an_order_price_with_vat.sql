-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more key in what a line of a purchase order may say, "price_gross", and three in what it answers: "price_gross", "net_cents" and "gross_cents".
--  An app of the last release sends none: its prices stay prices before VAT, and a line it saves again unchanged keeps its choice)
-- audience: all row readers (whoever reads the lines of an order reads the choice beside the price)
--
-- The price of a line of a purchase order may have the VAT in it.
--
--   * The line keeps the price as it was typed and whether the VAT is in it. Every line that stands has a price before VAT, as it had.
--   * One function says what a line comes to, before VAT and with it, rounded as a line of an invoice is. The value of what arrived, the
--     project's documents and the value of the goods in stock take the amount before VAT from the same reckoning.
--   * A supplier's bill for an order whose arrived lines all have the VAT in the price agrees by the amount with VAT as well: how the supplier
--     rounds the tax of each line makes no difference then.
--   * A linked business is told the price before VAT, in whole cents. As long as it answers with that price, the line keeps the one typed.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

alter table public.purchase_order_lines add column price_gross boolean not null default false,
  add constraint purchase_order_lines_price_gross check (not price_gross or vat_rate_percent is not null);
comment on column public.purchase_order_lines.price_gross is 'Whether unit_price_cents has the VAT in it; without it the price is one before VAT.';

create function public.purchase_order_line_amounts(l public.purchase_order_lines, p_quantity numeric, out net bigint, out gross bigint)
language sql immutable set search_path to 'public' as $function$
  -- what a quantity of this line comes to, rounded once as standalone_invoice_line_v1 rounds a line with this basis
  select case when l.price_gross then public.vat_split_net(a.amount, l.vat_rate_percent) else a.amount end,
         case when l.price_gross then a.amount else a.amount + round(a.amount * coalesce(l.vat_rate_percent, 0) / 100)::bigint end
    from (select round(p_quantity * l.unit_price_cents)::bigint as amount) a
$function$;
revoke execute on function public.purchase_order_line_amounts(public.purchase_order_lines, numeric) from public, anon, authenticated;

-- restates 1152
create or replace function public.purchase_order_expected_cents(p_order_id uuid)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select coalesce(sum((public.purchase_order_line_amounts(l, l.received_quantity)).net), 0)::bigint
    from public.purchase_order_lines l where l.order_id = p_order_id;
$function$;

create or replace function public.purchase_variance(p_purchase_id uuid)
returns table(agrees boolean, expected_cents bigint)
language sql stable security definer set search_path to 'public' as $function$
  with bill as (
    select d.id, d.workspace_id, d.currency, o.id as order_id, o.currency as order_currency,
           coalesce((public.setting_value(d.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0) as tolerance
      from public.purchase_documents d
      join public.purchase_orders o on o.id = d.purchase_order_id and o.workspace_id = d.workspace_id
     where d.id = p_purchase_id
  ), papers as (
    -- this bill and the approved ones before it, each less its credit notes, before VAT and with it
    select b.id = d.id as this, public.purchase_billed_net_cents(b.id) as net,
           (select coalesce(sum(case when k.id = b.id then x.gross_cents else -x.gross_cents end), 0) from public.purchase_documents k
              join public.purchase_lines x on x.purchase_id = k.id
             where k.id = b.id or k.original_document_id = b.id and k.kind = 'credit_note' and k.state = 'approved') as gross
      from bill d join public.purchase_documents b on b.workspace_id = d.workspace_id and b.purchase_order_id = d.order_id
     where b.id = d.id or b.kind = 'bill' and b.state = 'approved'
  ), said as (
    select sum(p.net) filter (where p.this) as net, sum(p.gross) filter (where p.this) as gross,
           coalesce(sum(p.net) filter (where not p.this), 0) as net_before, coalesce(sum(p.gross) filter (where not p.this), 0) as gross_before from papers p
  ), arrived as (
    -- the amount with VAT is one the order names only where every price of what arrived has it
    select case when bool_and(l.price_gross) then sum((public.purchase_order_line_amounts(l, l.received_quantity)).gross) end as gross
      from bill d join public.purchase_order_lines l on l.order_id = d.order_id and l.received_quantity > 0
  )
  select d.order_currency = d.currency
           and (abs(s.net - x.net) * 100 <= d.tolerance * x.net or coalesce(abs(s.gross - x.gross) * 100 <= d.tolerance * x.gross, false)),
         x.net
    from bill d cross join said s cross join arrived a
   cross join lateral (select greatest(public.purchase_order_expected_cents(d.order_id) - s.net_before, 0)::bigint as net,
                              case when a.gross is not null then greatest(a.gross - s.gross_before, 0) end as gross) x;
$function$;

-- restates 1437: 7 of 105 lines change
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
$function$;

-- restates 0681
CREATE OR REPLACE FUNCTION public.purchase_order_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
begin
  select o.state into v_state from public.purchase_orders o
   where o.id = coalesce(new.order_id, old.order_id);
  if v_state is null or v_state = 'draft' then return coalesce(new, old); end if;
  -- After the draft, only what was received moves (the goods receipt).
  if tg_op = 'UPDATE'
     and (new.order_id, new.line_no, new.service_id, new.variant_id, new.description, new.quantity, new.unit,
          new.unit_price_cents, new.price_gross, new.vat_rate_percent)
         is not distinct from
         (old.order_id, old.line_no, old.service_id, old.variant_id, old.description, old.quantity, old.unit,
          old.unit_price_cents, old.price_gross, old.vat_rate_percent) then
    return new;
  end if;
  if public.interworkspace_line_moves(tg_op, old, new) then return coalesce(new, old); end if;
  raise exception 'the lines of a sent purchase order are frozen' using errcode = 'DKG32',
    detail = jsonb_build_object('reason', 'not_draft', 'state', v_state)::text;
end;
$function$;
revoke execute on function public.purchase_order_expected_cents(uuid) from public, anon;
revoke execute on function public.purchase_variance(uuid) from public, anon;
revoke execute on function public.interworkspace_into_purchase_order(interworkspace_orders, uuid, jsonb, uuid, uuid) from public, anon;
revoke execute on function public.purchase_order_lines_guard() from public, anon;

do $patch$
begin
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.save_purchase_order_core(uuid,uuid,uuid,integer,jsonb)'::regprocedure),
    $a$  v_variant uuid;
begin$a$, $n$  v_variant uuid;
  v_gross boolean;
begin$n$),
    $a$    insert into public.purchase_order_lines
      (workspace_id, order_id, line_no, service_id, description, quantity, unit,
       unit_price_cents, vat_rate_percent, vat_rate_id, variant_id)
    values (p_workspace_id, v_order.id, n, v_item, left(v_desc, 500), v_qty,
            left(btrim(coalesce(e ->> 'unit', '')), 20), v_price, v_rate, v_rate_id, v_variant);$a$,
    $n$    -- an app of before does not send the key: a line with the same words, price and rate keeps its choice
    v_gross := case when jsonb_typeof(e -> 'price_gross') = 'boolean' then (e ->> 'price_gross')::boolean
      else exists (select 1 from jsonb_array_elements(v_was) w where (w ->> 'price_gross')::boolean and w ->> 'description' = left(v_desc, 500)
                      and (w ->> 'unit_price_cents')::bigint = v_price and (w ->> 'vat_rate_percent')::numeric = v_rate) end;
    if v_gross and v_rate is null then
      perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].price_gross', n - 1), 'reason', 'unexpected'), 'a price with VAT in it needs the rate of the line');
    end if;
    insert into public.purchase_order_lines
      (workspace_id, order_id, line_no, service_id, description, quantity, unit,
       unit_price_cents, price_gross, vat_rate_percent, vat_rate_id, variant_id)
    values (p_workspace_id, v_order.id, n, v_item, left(v_desc, 500), v_qty,
            left(btrim(coalesce(e ->> 'unit', '')), 20), v_price, v_gross, v_rate, v_rate_id, v_variant);$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.purchase_order_json(uuid)'::regprocedure),
    $a$'unit', l.unit, 'unit_price_cents', l.unit_price_cents,$a$,
    $n$'unit', l.unit, 'unit_price_cents', l.unit_price_cents, 'price_gross', l.price_gross,
               'net_cents', (public.purchase_order_line_amounts(l, l.quantity)).net, 'gross_cents', (public.purchase_order_line_amounts(l, l.quantity)).gross,$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_line_moves(text,purchase_order_lines,purchase_order_lines)'::regprocedure),
    $a$(p_new.unit_price_cents, p_new.vat_rate_percent) is distinct from (p_old.unit_price_cents, p_old.vat_rate_percent)$a$,
    $n$(p_new.unit_price_cents, p_new.price_gross, p_new.vat_rate_percent) is distinct from (p_old.unit_price_cents, p_old.price_gross, p_old.vat_rate_percent)$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.project_documents(uuid,uuid)'::regprocedure),
    $a$sum(round(l.quantity*l.unit_price_cents))::bigint$a$, $n$sum((public.purchase_order_line_amounts(l,l.quantity)).net)::bigint$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.stock_put_away_apply(uuid,uuid,uuid,uuid,jsonb)'::regprocedure),
    $a$'unit_price_cents', v_ol.unit_price_cents, 'units', e -> 'units'));$a$,
    $n$'unit_price_cents', v_ol.unit_price_cents, 'price_vat', case when v_ol.price_gross then v_ol.vat_rate_percent else 0 end, 'units', e -> 'units'));$n$),
    $a$      v_total := round((select min((x ->> 'unit_price_cents')::numeric) from jsonb_array_elements(v_plan) x where x ->> 'key' = g.key)
                       * v_gentered * coalesce(v_rate, 1)
                       * power(10::numeric, public.currency_minor_digits(v_wscur) - public.currency_minor_digits(v_order.currency)));$a$,
    $n$      -- goods are worth the amount before VAT: the VAT leaves a price that has it, in the one rounding at the end
      v_total := round((select (x ->> 'unit_price_cents')::numeric * v_gentered * coalesce(v_rate, 1) * power(10::numeric, public.currency_minor_digits(v_wscur) - public.currency_minor_digits(v_order.currency)) * 100 / (100 + (x ->> 'price_vat')::numeric)
                          from jsonb_array_elements(v_plan) x where x ->> 'key' = g.key
                         order by (x ->> 'unit_price_cents')::numeric * 100 / (100 + (x ->> 'price_vat')::numeric) limit 1));$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_purchase_terms(purchase_orders)'::regprocedure),
    $a$sum(round(l.quantity * l.unit_price_cents))::bigint$a$, $n$sum((public.purchase_order_line_amounts(l, l.quantity)).net)::bigint$n$),
    $a$'unit_price_cents', l.unit_price_cents,$a$, $n$'unit_price_cents', (public.purchase_order_line_amounts(l, 1)).net,$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_firm(interworkspace_orders,text)'::regprocedure),
    $a$sum(round(l.received_quantity * l.unit_price_cents))::bigint$a$, $n$sum((public.purchase_order_line_amounts(l, l.received_quantity)).net)::bigint$n$);
end
$patch$;

select public.set_deskilo_schema_version(1563);
