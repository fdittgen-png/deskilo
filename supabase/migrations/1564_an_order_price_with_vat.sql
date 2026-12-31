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
--   * A linked business is told the price before VAT, in whole cents, as every server reads it, and beside it the price as typed with its rate
--     ("price_with_vat"). A server that knows the word gives its order that price where its own VAT rate is the same; else, and on a server of
--     before, the order has the price before VAT. Two orders agree when their lines come to the same amount: the cent of one rounding
--     holds up nobody, a larger difference is a change that somebody confirms. A price with VAT of the seller comes to the buyer the same way.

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

create function public.interworkspace_line_net(p_line jsonb)
returns numeric language sql immutable set search_path to '' as $function$
  -- what a line of the terms comes to before VAT: of a price with VAT the VAT leaves the amount, not the price a piece
  select case when p_line -> 'price_with_vat' is null then round((p_line ->> 'quantity')::numeric * (p_line ->> 'unit_price_cents')::numeric)
              else public.vat_split_net(round((p_line ->> 'quantity')::numeric * (p_line #>> '{price_with_vat,cents}')::numeric)::bigint, (p_line #>> '{price_with_vat,percent}')::numeric) end
$function$;
create function public.interworkspace_same_price(p_a jsonb, p_b jsonb)
returns boolean language sql immutable set search_path to '' as $function$
  -- the price before VAT is the same, and where both say one with VAT, that too. Where only one says it, the lines come to the same amount
  -- before VAT, but for the cent of one rounding: over many pieces the rounded price a piece is another amount
  select p_a ->> 'unit_price_cents' is not distinct from p_b ->> 'unit_price_cents'
     and case when p_a -> 'price_with_vat' is null and p_b -> 'price_with_vat' is null then true
              when p_a -> 'price_with_vat' is null or p_b -> 'price_with_vat' is null
                then coalesce(abs(public.interworkspace_line_net(p_a) - public.interworkspace_line_net(p_b)) <= 1, false)
              else p_a -> 'price_with_vat' = p_b -> 'price_with_vat' end
$function$;
create function public.interworkspace_price_with_vat(p_line jsonb, p_said jsonb)
returns jsonb language sql immutable set search_path to '' as $function$
  -- the price with VAT of a line of the seller, where the frozen amounts [p_said] are what a purchase order reckons from it
  select jsonb_build_object('cents', c.cents::bigint, 'percent', trim_scale(c.percent)::text)
    from (select (p_line ->> 'unit_price')::numeric * 100 as cents, (p_said #>> '{tax_facts,vat_percent}')::numeric as percent, (p_line ->> 'quantity')::numeric as quantity) c
   where p_line ->> 'basis' = 'gross' and (p_line ->> 'base_quantity')::numeric = 1 and c.percent > 0 and c.cents = trunc(c.cents)
     and public.vat_split_net(round(c.quantity * c.cents)::bigint, c.percent) = (p_said #>> '{amounts,net_minor}')::bigint
$function$;
create function public.interworkspace_sales_price(p_workspace_id uuid, p_customer uuid, p_own jsonb, p_line jsonb)
returns jsonb language sql stable security definer set search_path to '' as $function$
  -- the price a line of the seller [p_own] gets from a line of the terms: the one with VAT only where the seller takes just that rate from this
  -- customer, so that it stays the price before VAT the buyer ordered at; else that price before VAT
  select jsonb_strip_nulls(case when t.percent = (p_line #>> '{price_with_vat,percent}')::numeric
             and public.vat_split_net((p_line #>> '{price_with_vat,cents}')::bigint, t.percent) = (p_line ->> 'unit_price_cents')::bigint
      then jsonb_build_object('unit_price', trim_scale((p_line #>> '{price_with_vat,cents}')::numeric / 100)::text, 'basis', 'gross')
      else jsonb_build_object('unit_price', trim_scale((p_line ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net') end)
    from (select 1) one
    left join lateral (select public.vat_rate_percent_at(public.draft_line_rate_id(w.id, p_own), public.workspace_today(w.id)) as percent
        from public.workspaces w cross join lateral public.standalone_invoice_buyer(w.id, p_customer) b(said)
       where w.id = p_workspace_id and p_line -> 'price_with_vat' is not null and w.vat_regime = 'vat_registered' and b.said ->> 'vat_treatment' in ('auto', 'domestic')
         and public.eu_country_code(b.said ->> 'country') = public.eu_country_code(w.country_code)) t on true
$function$;
create function public.interworkspace_buyer_rate(p_workspace_id uuid, p_item_id uuid, p_line jsonb)
returns uuid language sql stable security definer set search_path to '' as $function$
  -- the buyer's own rate for a price with VAT of the seller, the item's first; none: the line has the price before VAT
  select r.id from public.vat_rates r left join public.services s on s.id = p_item_id and s.vat_rate_id = r.id
   where r.workspace_id = p_workspace_id and r.active and r.percent = (p_line #>> '{price_with_vat,percent}')::numeric
   order by s.id is null, r.is_default desc, r.id limit 1
$function$;
create function public.interworkspace_line_price(l public.purchase_order_lines, p_quantity text)
returns jsonb language sql immutable set search_path to '' as $function$
  -- the price of a line of the buyer as the terms say it, at this quantity
  select jsonb_strip_nulls(jsonb_build_object('quantity', p_quantity, 'unit_price_cents', (public.purchase_order_line_amounts(l, 1)).net,
    'price_with_vat', case when l.price_gross then jsonb_build_object('cents', l.unit_price_cents, 'percent', trim_scale(l.vat_rate_percent)::text) end))
$function$;
create function public.interworkspace_purchase_price(l public.purchase_order_lines, p_sale jsonb, out cents bigint, out gross boolean)
language sql immutable set search_path to '' as $function$
  -- the price a line of the buyer has after the seller's: its own while the two are the same, else the seller's, with VAT where the rate is the line's
  select case when x.same then l.unit_price_cents when x.gross then (p_sale #>> '{price_with_vat,cents}')::bigint else (p_sale ->> 'unit_price_cents')::bigint end,
         case when x.same then l.price_gross else x.gross end
    from (select public.interworkspace_same_price(p_sale, public.interworkspace_line_price(l, p_sale ->> 'quantity')) as same,
                 coalesce((p_sale #>> '{price_with_vat,percent}')::numeric = l.vat_rate_percent, false) as gross) x
$function$;
revoke execute on function public.interworkspace_line_net(jsonb) from public, anon, authenticated;
revoke execute on function public.interworkspace_same_price(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.interworkspace_price_with_vat(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.interworkspace_sales_price(uuid, uuid, jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.interworkspace_buyer_rate(uuid, uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.interworkspace_line_price(public.purchase_order_lines, text) from public, anon, authenticated;
revoke execute on function public.interworkspace_purchase_price(public.purchase_order_lines, jsonb) from public, anon, authenticated;

-- restates 1437: 19 of 113 lines change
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
        -- the buyer's own words, item and rate stay, and its price as typed as long as the seller's is the same
        v_line := (x.purchase ->> 'id')::uuid;
        update public.purchase_order_lines l set quantity = (x.sale ->> 'quantity')::numeric, price_gross = (public.interworkspace_purchase_price(l, x.sale)).gross,
              unit_price_cents = (public.interworkspace_purchase_price(l, x.sale)).cents
         where l.id = v_line and (l.quantity, l.unit_price_cents, l.price_gross)
           is distinct from ((x.sale ->> 'quantity')::numeric, (public.interworkspace_purchase_price(l, x.sale)).cents, (public.interworkspace_purchase_price(l, x.sale)).gross);
      else
        select f.item_id, y.id as variant_id, u.known, -- a variant that is none of the buyer's stands in the text, for a person to choose
               left(public.interworkspace_line_text(case when y.id is null then public.interworkspace_variant_text(x.sale) else x.sale end, u.known), 500) as said, case when u.known then coalesce(x.sale #>> '{unit,code}', '') else '' end as unit,
               r.id as rate_id, r.percent, public.interworkspace_buyer_rate(p_order.buyer_workspace_id, f.item_id, x.sale) as gross_rate into k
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
              quantity = (x.sale ->> 'quantity')::numeric, price_gross = (public.interworkspace_purchase_price(l, x.sale)).gross,
              unit_price_cents = (public.interworkspace_purchase_price(l, x.sale)).cents
            from (select public.interworkspace_variant_named(w.service_id, x.sale ->> 'variant') as variant from public.purchase_order_lines w where w.id = v_line) n
           where l.id = v_line;
        elsif x.purchase is null then
          insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, description, quantity, unit, unit_price_cents, price_gross, vat_rate_percent, vat_rate_id, variant_id)
          values (v_order.workspace_id, v_order.id, v_next, k.item_id, k.said, (x.sale ->> 'quantity')::numeric, k.unit,
                  case when k.gross_rate is null then (x.sale ->> 'unit_price_cents')::bigint else (x.sale #>> '{price_with_vat,cents}')::bigint end, k.gross_rate is not null,
                  case when k.gross_rate is null then k.percent else (x.sale #>> '{price_with_vat,percent}')::numeric end, coalesce(k.gross_rate, k.rate_id), k.variant_id)
          returning id into v_line;
          v_first := coalesce(v_first, v_next);
          v_next := v_next + 1;
        else
          v_line := (x.purchase ->> 'id')::uuid;
          update public.purchase_order_lines l set service_id = k.item_id, variant_id = k.variant_id, description = k.said, unit = k.unit, quantity = (x.sale ->> 'quantity')::numeric,
              unit_price_cents = case when k.gross_rate is null then (x.sale ->> 'unit_price_cents')::bigint else (x.sale #>> '{price_with_vat,cents}')::bigint end, price_gross = k.gross_rate is not null,
              vat_rate_id = coalesce(k.gross_rate, k.rate_id, l.vat_rate_id),
              vat_rate_percent = case when k.gross_rate is null then coalesce(k.percent, l.vat_rate_percent) else (x.sale #>> '{price_with_vat,percent}')::numeric end
           where l.id = v_line;
        end if;
      end if;
      -- a price with VAT under a rate the line does not have, that no price a piece before VAT comes to: the seller is told, and says one
      if x.sale ? 'price_with_vat' and not (select public.interworkspace_same_price(x.sale, public.interworkspace_line_price(l, x.sale ->> 'quantity')) from public.purchase_order_lines l where l.id = v_line) then
        raise exception 'the line cannot come to the amount of the seller' using errcode = 'check_violation';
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
    $a$'unit_price_cents', l.unit_price_cents,$a$, $n$'unit_price_cents', (public.purchase_order_line_amounts(l, 1)).net,
        'price_with_vat', case when l.price_gross then jsonb_build_object('cents', l.unit_price_cents, 'percent', trim_scale(l.vat_rate_percent)::text) end,$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_firm(interworkspace_orders,text)'::regprocedure),
    $a$sum(round(l.received_quantity * l.unit_price_cents))::bigint$a$, $n$sum((public.purchase_order_line_amounts(l, l.received_quantity)).net)::bigint$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_sales_terms(uuid,text,jsonb,jsonb,date,date,date)'::regprocedure),
    $a$    if v_cents is null or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then v_cents := v_net / v_qty; end if;
    if v_cents is null or v_cents < 0 or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then
$a$,
    $n$    if public.interworkspace_price_with_vat(v_in, v_said) is not null then
      v_cents := public.interworkspace_line_net(jsonb_build_object('quantity', '1', 'price_with_vat', public.interworkspace_price_with_vat(v_in, v_said)));
    elsif v_cents is null or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net then v_cents := v_net / v_qty; end if;
    if v_cents is null or v_cents < 0 or v_cents <> trunc(v_cents) or round(v_qty * v_cents) <> v_net and public.interworkspace_price_with_vat(v_in, v_said) is null then
$n$),
    $a$'unit_price_cents', v_cents::bigint,$a$,
    $n$'unit_price_cents', v_cents::bigint, 'price_with_vat', public.interworkspace_price_with_vat(v_in, v_said),$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_agree(interworkspace_orders,jsonb,jsonb)'::regprocedure),
    $a$x.sale ->> 'unit_price_cents' is distinct from x.purchase ->> 'unit_price_cents'$a$,
    $n$not public.interworkspace_same_price(x.sale, x.purchase)$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_into_sales_draft(interworkspace_orders,uuid,jsonb,uuid)'::regprocedure),
    $a$w.e ->> 'unit_price_cents' = x.sale ->> 'unit_price_cents')
        then own.e || jsonb_build_object('quantity', w.e -> 'quantity')
      else public.interworkspace_sales_line($a$,
    $n$public.interworkspace_same_price(w.e, x.sale || jsonb_build_object('quantity', w.e -> 'quantity')))
        then own.e || jsonb_build_object('quantity', w.e -> 'quantity')
      -- the price is chosen by the rate the line keeps, not by the one of the item
      else (select m.line || public.interworkspace_sales_price(v_sale.workspace_id, v_sale.subject_member_id, m.line, w.e) from (select public.interworkspace_sales_line($n$),
    $a$and not (another.variant and o.key = 'variant_id')) end order by w.i)$a$,
    $n$and not (another.variant and o.key = 'variant_id')) as line) m) end order by w.i)$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_sales_line(uuid,uuid,jsonb)'::regprocedure),
    $a$  select jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'id',$a$,
    $n$  select said.line || public.interworkspace_sales_price(p_workspace_id, p_customer, said.line, p_line) from (select jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'id',$n$),
    $a$f.item_id) as known) k;$a$,
    $n$f.item_id) as known) k) said(line);$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.remote_order_line_choose_v1(uuid,text,text,uuid,uuid)'::regprocedure),
    $a$where v.id = v_item.vat_rate_id and v.active)));
$a$,
    $n$where v.id = v_item.vat_rate_id and v.active)));
  v_line := v_line || public.interworkspace_sales_price(r.workspace_id, v_customer, v_line, (select e from jsonb_array_elements(r.terms -> 'lines') e where e ->> 'id' = p_line_id));
$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.remote_order_draft_same(remote_orders,customer_order_revisions)'::regprocedure),
    $a$(d ->> 'unit_price')::numeric = (t ->> 'unit_price_cents')::numeric / 100
             and coalesce(d ->> 'basis', 'net') = 'net'$a$,
    $n$case when coalesce(d ->> 'basis', 'net') = 'net' then public.interworkspace_same_price(t, jsonb_build_object('quantity', t ->> 'quantity', 'unit_price_cents', trim_scale((d ->> 'unit_price')::numeric * 100)::text))
                  -- a price with VAT is the one that was sent, under the rate it was sent with
                  else (select p.price ->> 'basis' = d ->> 'basis' and (p.price ->> 'unit_price')::numeric = (d ->> 'unit_price')::numeric from public.remote_business_links l
                         cross join lateral public.interworkspace_sales_price(o.workspace_id, l.member_id, d, t) p(price) where l.link_id = o.link_id) end$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_make_purchase_order_core(uuid,uuid,uuid,jsonb,jsonb,uuid)'::regprocedure),
    $a$'unit_price_cents', l.e -> 'unit_price_cents',
        'vat_rate_id', (select r.id from public.services s join public.vat_rates r on r.id = s.vat_rate_id and r.active where s.id = f.item_id))) order by l.i)$a$,
    $n$'unit_price_cents', case when g.id is null then l.e -> 'unit_price_cents' else l.e #> '{price_with_vat,cents}' end, 'price_gross', case when g.id is not null then true end,
        'vat_rate_id', coalesce(g.id, (select r.id from public.services s join public.vat_rates r on r.id = s.vat_rate_id and r.active where s.id = f.item_id)))) order by l.i)$n$),
    $a$l.e #>> '{unit,code}') as known) k)));$a$,
    $n$l.e #>> '{unit,code}') as known) k
     cross join lateral (select public.interworkspace_buyer_rate(p_workspace_id, f.item_id, l.e) as id) g)));$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_accept(interworkspace_orders,uuid,integer,uuid,boolean)'::regprocedure),
    $a$    if (select sum(round(l.quantity * l.unit_price_cents)) from public.purchase_order_lines l where l.order_id = v_made)
       is distinct from (p_row.payload ->> 'net_cents')::numeric then$a$,
    $n$    -- a buyer without the seller's rate has the price before VAT a piece, as long as its lines come to the same amount but for a cent
    if coalesce((select sum((public.purchase_order_line_amounts(l, l.quantity)).net) from public.purchase_order_lines l where l.order_id = v_made)
         not in ((p_row.payload ->> 'net_cents')::numeric, (select sum(public.interworkspace_line_net(case when public.interworkspace_buyer_rate(v_mine, null, e) is null then e - 'price_with_vat' else e end))
                   from jsonb_array_elements(p_row.payload -> 'lines') e)), true)
       or exists (select 1 from jsonb_array_elements(p_row.payload -> 'lines') e where public.interworkspace_buyer_rate(v_mine, null, e) is null and not public.interworkspace_same_price(e, e - 'price_with_vat')) then$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_weigh(interworkspace_orders,text,jsonb,jsonb)'::regprocedure),
    $a$,several_codes,code_of_item}'$a$,
    $n$,several_codes,code_of_item,price_with_vat}'$n$),
    $a$  select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::numeric)) into v_was from jsonb_array_elements(v_first -> 'lines') e;
  select sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::numeric)) into v_now from jsonb_array_elements(p_terms -> 'lines') e;$a$,
    $n$  select sum(public.interworkspace_line_net(e)) into v_was from jsonb_array_elements(v_first -> 'lines') e;
  select sum(public.interworkspace_line_net(e)) into v_now from jsonb_array_elements(p_terms -> 'lines') e;$n$);
  execute pg_temp.anchor_replace(pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_wish_follows(uuid,jsonb)'::regprocedure),
    $a$jsonb_agg(l.e || case when t.e ? 'unit_price_cents' then jsonb_build_object('unit_price_cents', t.e -> 'unit_price_cents') else '{}' end$a$,
    $n$jsonb_agg(case when t.e ? 'unit_price_cents' then l.e - 'price_with_vat' || jsonb_strip_nulls(jsonb_build_object('unit_price_cents', t.e -> 'unit_price_cents', 'price_with_vat', t.e -> 'price_with_vat')) else l.e end$n$),
    $a$sum(round((e ->> 'quantity')::numeric * (e ->> 'unit_price_cents')::bigint))::bigint$a$,
    $n$sum(public.interworkspace_line_net(e))::bigint$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.change_counterpart_v1(uuid,uuid,integer,jsonb,date,uuid)'::regprocedure),
    $a$sum(round((x.l ->> 'quantity')::numeric * (x.l ->> 'unit_price_cents')::bigint))::bigint$a$,
    $n$sum(public.interworkspace_line_net(x.l))::bigint$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.remote_order_terms_ok(jsonb)'::regprocedure),
    $a$             and length(coalesce(e ->> 'article_code', '')) <= 200$a$,
    $n$             and (e -> 'price_with_vat' is null or coalesce(e #>> '{price_with_vat,cents}', '') ~ '^[0-9]{1,12}$' and coalesce(e #>> '{price_with_vat,percent}', '') ~ '^[0-9]{1,3}([.][0-9]{1,4})?$')
             and length(coalesce(e ->> 'article_code', '')) <= 200$n$);
end
$patch$;

select public.set_deskilo_schema_version(1564);
