-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions, one of them an RPC; new line keys and new keys per revision in the quote's and the order's JSON. An
--  app of the last release sends no price_source: a line it did not change keeps its stored source, a line it changed
--  or added is stored as a typed price, exactly as sent.)
--
-- Every line of a quote or an order says where its price comes from, and the server applies the configured one.
--
-- The configured price of a catalogue item for a customer, on the document's date (document_line_price):
--   1. the price agreed for the item in the customer's negotiation in force on that date (negotiated_price);
--   2. else the lower of the price item_unit_price gives (promo while the item's promotion runs, else list) and the
--      list price less the negotiation's percentage (negotiated_discount);
--   3. none: no item, no conversion to the line's unit, or a currency that is not the business's.
-- Negotiations count only while priceNegotiations is on, promotions only while promotions is. A variant with a price of
-- its own is priced from it, and the item's promotion and unit prices, which are set for the item's own price, are not
-- applied to it. A price agreed for the item holds for its variants, and is converted to the line's unit by the unit's
-- factor. A percentage is rounded to the currency's smallest unit, as at the till. The catalogue's prices include VAT, so
-- a configured line's basis is gross.
--
-- The line keys price_source (negotiated_price, negotiated_discount, promo, list, manual, none), list_unit_price,
-- discount_percent and agreed_from, the first day of the negotiation that gave the price:
--   * the client sends price_source alone, and only the word manual is taken from it: any other word asks for the
--     configured price, which the server works out and writes over what was sent. unit_price stays the price after the
--     discount, so the issuer and the invoice read what they always read.
--   * a line made from an accepted quote line keeps the price the quote gave while its item, unit and price are the
--     quote's: what the customer accepted is not priced again. A return order's line keeps the price of the order it
--     takes back from in the same way, and a line of an amendment the price it was confirmed at: while its item, variant
--     and unit stay, the configured price of the day reaches it only when the save asks for it by sending another price
--     or source than the confirmed one.
--   * a price is kept only in the currency it was accepted in: a draft that follows the business into another currency
--     never reads the old amount as one of the new.
--   * a kept price that was replaced once does not come back: a line keeps an accepted price only while the draft still
--     stores it, so the draft itself says which lines were priced again.
--   * confirming an order and sending a quote work the configured prices out again and refuse (DKQ13) when one differs,
--     the detail naming each line with its saved and its current price: line_1_unit_price:10:12.
--
-- The quote's and the order's JSON say per revision line_prices {line_id: {source, list_unit_price, discount_percent,
-- agreed_from}}: a sent or confirmed revision's lines are the issuer's, which carry none of the four. The order's says per draft accepted_lines [line_id], the lines whose price is kept, so an editor asks no new price for them.

-- ── the price of a unit ─────────────────────────────────────────────────────────────────────────────────────────────
-- The price of one [p_unit] of item [p_item_id], starting from [p_price], a price of its inventory unit. With [p_own] a
-- unit's own price (the item's, else its group's) stands before the conversion; without it only the factor counts,
-- which is what a price agreed for the item itself needs. Refuses an unknown item (DKG04) and a unit with no
-- conversion (DKG02).
create or replace function public.item_unit_price_from(p_workspace_id uuid, p_item_id uuid, p_unit text, p_price bigint,
  p_own boolean)
returns bigint language plpgsql stable security definer set search_path = public as $fn$
declare
  v_inventory text;
  v_own bigint;
  v_num bigint;
  v_den bigint;
begin
  select s.inventory_unit into v_inventory
    from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_inventory is null then
    raise exception 'unknown item' using errcode = 'DKG04';
  end if;
  if btrim(coalesce(p_unit, '')) = '' or p_unit = v_inventory then
    return p_price;
  end if;
  if p_own then
    select i.price_cents into v_own from public.item_units i where i.item_id = p_item_id and i.unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
    select g.sale_price into v_own from public.item_group_unit_values(p_item_id) g where g.sale_unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
  end if;
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_unit, v_inventory) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_unit, v_inventory using errcode = 'DKG02';
  end if;
  return round(p_price::numeric * v_num / v_den)::bigint;
end;
$fn$;
revoke execute on function public.item_unit_price_from(uuid, uuid, text, bigint, boolean) from public, anon, authenticated;

-- The price one [p_unit] of an item sells at today: its promotion while it runs, else its own price, by the unit rules
-- of item_unit_price_from. Same answers and refusals as before; the unit rules moved out so that a price without the
-- promotion can follow them too.
-- restates 1096
create or replace function public.item_unit_price(p_workspace_id uuid, p_item_id uuid, p_unit text)
returns bigint language sql stable security definer set search_path = public as $fn$
  select public.item_unit_price_from(p_workspace_id, p_item_id, p_unit,
    (select coalesce(public.item_promo_price(s), s.price_cents)::bigint
       from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id), true);
$fn$;
revoke execute on function public.item_unit_price(uuid, uuid, text) from public, anon, authenticated;

-- ── the configured price of a line ──────────────────────────────────────────────────────────────────────────────────
-- What [p_workspace_id] charges customer [p_member_id] (null: nobody named yet) for one [p_unit] of catalogue item or
-- service [p_item_id], as variant [p_variant_id], on a document dated [p_on] in [p_currency] (null: the business's):
-- {found, unit_price, basis, list_unit_price, discount_percent, agreed_from, source}, amounts as decimal text in the
-- currency; agreed_from is the negotiation's first day when it gave the price, else null.
create or replace function public.document_line_price(p_workspace_id uuid, p_member_id uuid, p_item_id uuid,
  p_variant_id uuid, p_unit text, p_on date, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_none constant jsonb := jsonb_build_object('found', false, 'unit_price', null, 'basis', null,
    'list_unit_price', null, 'discount_percent', null, 'agreed_from', null, 'source', 'none');
  v_item public.services;
  v_currency text;
  v_scale numeric;
  v_unit text;
  v_variant public.item_variants;
  v_list bigint;
  v_today bigint;
  v_deal public.price_negotiations;
  v_agreed bigint;
  v_less bigint;
  v_price bigint;
  v_percent numeric;
  v_source text;
begin
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  -- a price is configured in the business's currency only: it is never read as an amount of another one
  if p_item_id is null or upper(btrim(coalesce(p_currency, v_currency))) is distinct from v_currency then
    return v_none;
  end if;
  select * into v_item from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_item.id is null then
    return v_none;
  end if;
  if p_variant_id is not null then
    select * into v_variant from public.item_variants v
     where v.id = p_variant_id and v.item_id = p_item_id and v.workspace_id = p_workspace_id;
    if v_variant.id is null then
      return v_none;
    end if;
  end if;
  -- a service has one price, whatever its line calls the unit
  v_unit := case when v_item.stockable then p_unit end;
  if p_member_id is not null and public.feature_effective(p_workspace_id, 'priceNegotiations') then
    select * into v_deal from public.price_negotiations n
     where n.workspace_id = p_workspace_id and n.member_id = p_member_id and n.status = 'active' and n.valid_from <= p_on;
  end if;
  begin
    if v_variant.price_cents is not null then
      v_list := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_variant.price_cents, false);
      v_today := v_list;
    else
      v_list := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_item.price_cents, true);
      v_today := public.item_unit_price(p_workspace_id, p_item_id, v_unit);
    end if;
    v_agreed := (v_deal.items -> 'services' ->> p_item_id::text)::bigint;
    if v_agreed is not null then
      v_agreed := public.item_unit_price_from(p_workspace_id, p_item_id, v_unit, v_agreed, false);
    end if;
  exception when sqlstate 'DKG02' or sqlstate 'DKG04' then
    -- the item has no price in this unit
    return v_none;
  end;
  v_less := round(v_list * (100 - v_deal.discount_percent) / 100);
  if v_agreed is not null then
    v_price := v_agreed;
    v_source := 'negotiated_price';
  elsif v_less < v_today then
    v_price := v_less;
    v_percent := v_deal.discount_percent;
    v_source := 'negotiated_discount';
  else
    v_price := v_today;
    v_source := case when v_today <> v_list then 'promo' else 'list' end;
  end if;
  v_scale := 10::numeric ^ public.currency_minor_digits(v_currency);
  return jsonb_build_object('found', true, 'unit_price', trim_scale(v_price / v_scale)::text, 'basis', 'gross',
    'list_unit_price', trim_scale(v_list / v_scale)::text, 'discount_percent', trim_scale(v_percent)::text,
    'agreed_from', case when v_source in ('negotiated_price', 'negotiated_discount') then v_deal.valid_from end,
    'source', v_source);
end
$fn$;
revoke execute on function public.document_line_price(uuid, uuid, uuid, uuid, text, date, text) from public, anon, authenticated;

-- The configured price as the editor of a quote or an order asks for it, before the line is saved: document_line_price
-- for whoever writes those documents. [p_quantity] is part of the question and changes no price: the business
-- configures none by quantity.
create or replace function public.order_line_price_v1(p_workspace_id uuid, p_member_id uuid, p_item_id uuid,
  p_variant_id uuid, p_unit text, p_quantity numeric, p_on_date date, p_currency text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  -- either document's writer may ask; without sales orders the quotes' own switch decides
  if public.feature_effective(p_workspace_id, 'salesOrders') then
    perform public.customer_order_actor(p_workspace_id);
  else
    perform public.customer_quote_actor(p_workspace_id);
  end if;
  if p_member_id is not null and not exists (
       select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id) then
    raise exception 'the customer is not of this business' using errcode = 'DKQ06', detail = 'member_id';
  end if;
  return public.document_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit,
    coalesce(p_on_date, public.workspace_today(p_workspace_id)), p_currency);
end
$fn$;
revoke execute on function public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text) from public, anon;
grant execute on function public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text)
  to authenticated, service_role;

-- ── the lines of a document ─────────────────────────────────────────────────────────────────────────────────────────
-- What of a line its price was given for, the price included: two lines with the same facts were priced alike.
create or replace function public.document_line_price_facts(p_line jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_array(p_line ->> 'item_id', p_line ->> 'variant_id', p_line ->> 'service_id',
    p_line #>> '{unit,code}', p_line ->> 'unit_price', p_line ->> 'basis', p_line ->> 'base_quantity');
$fn$;
revoke execute on function public.document_line_price_facts(jsonb) from public, anon, authenticated;

-- The price keys of the line order line [p_line] repeats, as the customer accepted them: the quote line its origin
-- names, or the line of the same identity in force in the order itself ([p_order], when it is amended) or, on a return
-- order, in the order [p_returns] it takes back from. Null when there is none, when the line's item, variant, unit,
-- price or source is no longer that line's, or when it was accepted in another currency than [p_currency] (null: the
-- business's).
create or replace function public.document_line_agreed(p_workspace_id uuid, p_line jsonb, p_source text, p_returns text,
  p_order uuid, p_currency text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_strip_nulls(jsonb_build_object('price_source', a.e -> 'price_source',
           'list_unit_price', a.e -> 'list_unit_price', 'discount_percent', a.e -> 'discount_percent',
           'agreed_from', a.e -> 'agreed_from'))
    from public.workspaces w
   cross join lateral (
      select q.e, coalesce(r.frozen #>> '{totals,currency}', w.currency_code) as currency from public.customer_quote_revisions r
       cross join lateral jsonb_array_elements(r.lines) q(e)
       where r.workspace_id = p_workspace_id and p_line #>> '{origin,kind}' = 'quote'
         and r.quote_id::text = p_line #>> '{origin,id}' and r.revision::text = p_line #>> '{origin,revision}'
         and q.e ->> 'line_id' = p_line #>> '{origin,line_id}'
      union all
      select o.e, public.customer_order_revision_currency(r) from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) o(e)
       where r.workspace_id = p_workspace_id and (r.order_id = p_order or r.order_id::text = p_returns)
         and r.status = 'confirmed' and r.superseded_at is null
         and o.e ->> 'line_id' = p_line ->> 'line_id') a
   where w.id = p_workspace_id and a.currency = coalesce(p_currency, w.currency_code)
     and a.e ->> 'price_source' = p_source
     and public.document_line_price_facts(a.e) = public.document_line_price_facts(p_line)
   limit 1;
$fn$;
revoke execute on function public.document_line_agreed(uuid, jsonb, text, text, uuid, text) from public, anon, authenticated;

-- The identities of the lines [p_lines] of the draft of order [p_order], which returns [p_returns] (null: none), whose
-- price is one the customer accepted in the draft's currency [p_currency]: a save keeps it, and the confirmation does not
-- judge it.
create or replace function public.document_lines_accepted(p_workspace_id uuid, p_lines jsonb, p_returns text, p_order uuid,
  p_currency text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(e -> 'line_id' order by i), '[]'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end)
         with ordinality t(e, i)
   where e ->> 'price_source' <> 'manual'
     and coalesce(e ->> 'item_id', e ->> 'service_id') is not null
     and public.document_line_agreed(p_workspace_id, e, e ->> 'price_source', p_returns, p_order, p_currency) is not null;
$fn$;
revoke execute on function public.document_lines_accepted(uuid, jsonb, text, uuid, text) from public, anon, authenticated;

-- The cleaned lines [p_lines] of a quote's or an order's save, each with its price and where it comes from. [p_sent] are
-- the lines as sent, in the same order, and [p_stored] the draft's lines before; the rest is document_line_price's
-- question, with the order [p_order] a draft amends or drafts (null: a new one, or a quote). A line sent as manual keeps
-- the price typed; one sent with another word keeps the price the customer accepted for it, else takes the configured
-- price, or keeps the typed one as none where nothing is configured. A line that says nothing keeps its stored source
-- while nothing its price was given for changed, else it is a typed price: an app that does not know the key never has
-- a price it shows replaced by another.
create or replace function public.document_lines_priced(p_workspace_id uuid, p_member_id uuid, p_sent jsonb, p_lines jsonb,
  p_stored jsonb, p_on date, p_currency text, p_returns text, p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_had jsonb;
  v_same boolean;
  v_item uuid;
  v_source text;
  v_agreed jsonb;
  v_price jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    v_item := coalesce(v_line ->> 'item_id', v_line ->> 'service_id')::uuid;
    v_line := v_line - array['price_source', 'list_unit_price', 'discount_percent', 'agreed_from'];
    v_had := null;
    select s into v_had
      from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
     where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
     limit 1;
    v_same := v_had is not null
              and public.document_line_price_facts(v_had) = public.document_line_price_facts(v_line);
    if jsonb_typeof(v_sent) = 'object' and v_sent ? 'price_source' then
      v_source := coalesce(nullif(v_sent ->> 'price_source', ''), 'list');
    else
      v_source := coalesce(case when v_same then v_had ->> 'price_source' end, 'manual');
    end if;
    if v_item is null then
      v_line := v_line || jsonb_build_object('price_source', 'none');
    elsif v_source = 'manual' then
      v_line := v_line || jsonb_build_object('price_source', 'manual');
    else
      -- an accepted price is kept only while the draft still stores it: once a save replaced it, sending it again does
      -- not bring it back. A line the draft does not store is new, and may only repeat a line of the order returned.
      v_agreed := null;
      if v_had is null or (v_same and v_had ->> 'price_source' = v_source) then
        v_agreed := public.document_line_agreed(p_workspace_id, v_line, v_source, p_returns,
                                                case when v_had is not null then p_order end, p_currency);
      end if;
      if v_agreed is not null then
        v_line := v_line || v_agreed;
      else
        v_price := public.document_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                              v_line #>> '{unit,code}', p_on, p_currency);
        v_line := v_line || case when (v_price ->> 'found')::boolean then jsonb_strip_nulls(jsonb_build_object(
            'unit_price', v_price -> 'unit_price', 'basis', v_price -> 'basis', 'base_quantity', '1',
            'price_source', v_price -> 'source', 'list_unit_price', v_price -> 'list_unit_price',
            'discount_percent', v_price -> 'discount_percent', 'agreed_from', v_price -> 'agreed_from'))
          else jsonb_build_object('price_source', 'none') end;
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return v_out;
end
$fn$;
revoke execute on function public.document_lines_priced(uuid, uuid, jsonb, jsonb, jsonb, date, text, text, uuid)
  from public, anon, authenticated;

-- Refuses (DKQ13) the stored lines [p_lines] of a document about to be confirmed or sent when the configured price of
-- one is no longer the price saved, naming each with both prices, line_<n>_unit_price:<saved>:<now>, the last empty
-- when nothing is configured any more. Typed prices and those the customer accepted, the confirmed ones of the order
-- [p_order] among them, are not judged, nor a document in another currency than the business's, which its own rule
-- refuses.
create or replace function public.document_prices_current(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_on date,
  p_currency text, p_returns text, p_order uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_changed text[] := '{}';
  v_line jsonb;
  v_idx bigint;
  v_item uuid;
  v_source text;
  v_price jsonb;
  v_found boolean;
begin
  if p_currency is not null
     and p_currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    return;
  end if;
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_item := coalesce(v_line ->> 'item_id', v_line ->> 'service_id')::uuid;
    v_source := coalesce(v_line ->> 'price_source', 'manual');
    if v_item is null or v_source = 'manual'
       or public.document_line_agreed(p_workspace_id, v_line, v_source, p_returns, p_order, p_currency) is not null then
      continue;
    end if;
    v_price := public.document_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                          v_line #>> '{unit,code}', p_on, p_currency);
    v_found := (v_price ->> 'found')::boolean;
    if (v_found and ((v_price ->> 'unit_price')::numeric <> (v_line ->> 'unit_price')::numeric
                     or v_price ->> 'basis' <> v_line ->> 'basis'))
       or (not v_found and v_source <> 'none') then
      v_changed := v_changed || ('line_' || v_idx || '_unit_price:' || (v_line ->> 'unit_price') || ':'
                                 || coalesce(v_price ->> 'unit_price', ''));
    end if;
  end loop;
  if cardinality(v_changed) > 0 then
    raise exception 'a configured price changed since the draft was saved' using errcode = 'DKQ13',
      detail = array_to_string(v_changed, ',');
  end if;
end
$fn$;
revoke execute on function public.document_prices_current(uuid, uuid, jsonb, date, text, text, uuid)
  from public, anon, authenticated;

-- Where the price of each line of [p_lines] comes from, by the line's identity: {source, list_unit_price,
-- discount_percent, agreed_from}. A line saved before the sources were kept has a typed price when it names an item, else none.
create or replace function public.document_line_prices(p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_strip_nulls(jsonb_build_object(
           'source', coalesce(e ->> 'price_source',
                              case when coalesce(e ->> 'item_id', e ->> 'service_id') is null then 'none' else 'manual' end),
           'list_unit_price', e -> 'list_unit_price', 'discount_percent', e -> 'discount_percent',
           'agreed_from', e -> 'agreed_from'))), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null;
$fn$;
revoke execute on function public.document_line_prices(jsonb) from public, anon, authenticated;

-- ── the order's save ────────────────────────────────────────────────────────────────────────────────────────────────
-- Saves the working draft of an order of [p_workspace_id]: a new order when [p_order_id] is null (its first revision,
-- a draft), else the open draft of that order at [p_expected_version]. The lines are cleaned as a quote's; a new
-- order's first save fills the header keys it does not name with its customer's (its usual method), a key named as
-- null included; a later save sending no header keeps the stored one, a header sent is merged key by key and a key
-- sent as null is removed. Every save states the draft's currency (the business's while the order was never
-- confirmed) and the order's kind; each line keeps its quote line and its day wanted, and every line that is not a
-- typed price, or one the customer accepted, takes the configured price in the currency the draft ends up in.
-- In place of a customer, a save may send [p_one_time_party], the party of a customer met once, with [p_request_id]:
-- the first save makes that customer, marked one-time, once per request id (a retry finds it and its order); a later
-- save of the draft of an order never confirmed edits its party. Answers the order, the revision, the version to edit
-- next and the draft's currency. Refused: an unknown customer (DKI01), an unknown order (DKQ01), another customer, no
-- open draft, a one-time customer named by a new order, a party the order may no longer change or a currency other
-- than the one the order was confirmed in (DKQ03), a stale draft (DKQ02), an invalid field or header key, a line
-- naming a currency, a party that is no object or sent beside a customer (DKQ06), one-time customers switched off
-- (DKQ10). Restated whole, as 1261 did: a patch would leave its text in two files.
-- restates 1261: 8 of 169 lines change
create or replace function public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid,
  p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text,
  p_notes text, p_lines jsonb, p_header jsonb default null, p_one_time_party jsonb default null,
  p_request_id uuid default null)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_lines jsonb;
  v_stored jsonb;
  v_header jsonb;
  v_on date;
  v_chk text[];
  v_party jsonb := nullif(p_one_time_party, 'null'::jsonb);
  v_made jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if v_party is not null then
    if public.feature_effective(p_workspace_id, 'oneTimeCustomers') is not true then
      raise exception 'one-time customers are not switched on in this business' using errcode = 'DKQ10';
    end if;
    if jsonb_typeof(v_party) <> 'object' then
      raise exception 'a one-time customer is a party of named fields' using errcode = 'DKQ06', detail = 'one_time_party';
    end if;
    if p_order_id is null then
      if p_subject is not null then
        raise exception 'an order names a customer or a one-time customer, not both' using errcode = 'DKQ06',
          detail = 'one_time_party';
      end if;
      -- the save's request id makes the customer once: a retry after a lost answer finds the same row; the order is
      -- then the customer's as though it had been named
      v_made := public.billing_customer_create_once(p_workspace_id, v_party, p_request_id);
      p_subject := (v_made ->> 'id')::uuid;
      update public.members set one_time = true
       where id = p_subject and workspace_id = p_workspace_id and status = 'customer' and not one_time
         and not coalesce((v_made ->> 'replayed')::boolean, false);
      -- the request already made its order: that order is the answer, as it was the first time
      select * into v_o from public.customer_orders where workspace_id = p_workspace_id and subject_member_id = p_subject;
      if v_o.id is not null then
        select * into v_rev from public.customer_order_revisions r
         where r.order_id = v_o.id order by r.revision desc limit 1;
        return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                                  'currency', public.customer_order_revision_currency(v_rev), 'replayed', true);
      end if;
    elsif p_subject is null then
      -- a later save of the draft may send the party alone: the order names its customer
      select o.subject_member_id into p_subject from public.customer_orders o
       where o.id = p_order_id and o.workspace_id = p_workspace_id;
    end if;
  elsif p_order_id is null and exists (select 1 from public.members m
                                        where m.id = p_subject and m.workspace_id = p_workspace_id and m.one_time) then
    -- a customer met once has its one order until the seller keeps it
    raise exception 'a one-time customer is named by its own order only' using errcode = 'DKQ03',
      detail = 'one_time_customer';
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order's contact is one of its customer's, copied as it stands, or a person typed
  v_header := public.customer_order_contact_set(p_workspace_id, p_subject, v_header);
  -- the order has one currency: a line naming its own is refused, even when it names the order's; the lines were
  -- cleaned above, so they are an array
  v_chk := array(select 'line_' || x.pos || '_currency' from jsonb_array_elements(p_lines) with ordinality x(e, pos)
                  where jsonb_typeof(x.e) = 'object' and x.e ? 'currency' order by x.pos);
  if cardinality(v_chk) > 0 then
    raise exception 'an order line has no currency of its own' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  v_on := coalesce(p_ordered_on, public.workspace_today(p_workspace_id));
  if p_requested_on is not null and (p_requested_on < v_on or p_requested_on > v_on + 366) then
    raise exception 'the delivery date is out of range' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if p_order_id is null then
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);
    -- a new order's lines come from no quote line
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
    -- the order's day wanted replaces its lines' days
    v_lines := public.document_lines_dated(p_lines, v_lines, '[]'::jsonb, p_requested_on, v_on);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    insert into public.customer_orders (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_o;
    -- what the customer gives fills only the keys the save does not name: a key named as null says "none" and keeps
    -- the customer's out; the nulls are then dropped, as every save drops them
    insert into public.customer_order_revisions
      (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, header)
    values (v_o.id, p_workspace_id, 1, v_on, p_requested_on, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_notes), ''), v_lines,
            (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
               from jsonb_each((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                - array(select jsonb_object_keys(v_header))) || v_header) e
              where e.value <> 'null'::jsonb))
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('order') d
    on conflict (workspace_id, journal) do nothing;
  else
    select * into v_o from public.customer_orders
     where id = p_order_id and workspace_id = p_workspace_id for update;
    if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
    if v_o.subject_member_id is distinct from p_subject then
      raise exception 'an order keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_order_revisions r
     where r.order_id = v_o.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the order first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
    v_stored := v_rev.lines;
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
    -- each line keeps the quote line it came from, by its identity, whatever its number or place
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
    -- the order's day wanted replaces its lines' days; a line that sends none keeps the one stored for it
    v_lines := public.document_lines_dated(p_lines, v_lines, v_rev.lines, p_requested_on, v_on);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    if v_party is not null then
      -- the party is the order's to edit only while its customer is one-time and the order was never confirmed: from
      -- the first confirmation on, the customer's own rules apply
      if v_o.status <> 'draft' or not exists (select 1 from public.members m where m.id = p_subject and m.one_time) then
        raise exception 'this order may no longer change its customer''s party' using errcode = 'DKQ03',
          detail = 'one_time_customer';
      end if;
      -- a billing customer has a name or a company, checked on the cleaned party before it is written, as when it was
      -- made: the table's own check would answer first, and in words no screen reads
      perform public.billing_manage_guard(p_workspace_id);
      v_made := public.billing_party_clean(v_party);
      if coalesce(v_made ->> 'company', '') = '' and coalesce(v_made ->> 'first_name', '') = ''
         and coalesce(v_made ->> 'last_name', '') = '' then
        raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
      end if;
      perform public.billing_party_save_v1(p_workspace_id, p_subject, v_party);
    end if;
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  -- priced only now: the currency the save sent may not be the one the draft is in, and a price is configured in the
  -- business's currency alone. A new order has no stored lines to compare with.
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines, v_lines, v_stored, v_on,
                                          v_rev.header ->> 'currency',
                                          coalesce(p_header ->> 'returns_order_id', v_o.returns_order_id::text), v_o.id);
  update public.customer_order_revisions set lines = v_lines where id = v_rev.id returning * into v_rev;
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  -- the answer says the currency the draft is in: a draft never confirmed takes the business's, whatever was sent,
  -- so the editor shows the currency the server kept
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                            'currency', v_rev.header ->> 'currency');
end;
$fn$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb,
  jsonb, jsonb, uuid) from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb,
  jsonb, jsonb, uuid) to authenticated;

-- ── the anchored changes ────────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the line cleaner: a line may say where its price comes from; the document's save decides what it is worth
  v_def := pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_missing := v_missing || (v_pre || 'requested_on');
  end if;
$o$,
    $n$    v_missing := v_missing || (v_pre || 'requested_on');
  end if;
  -- where the price comes from, as the client says it: document_lines_priced takes only the word manual from it
  if coalesce(p_line ->> 'price_source', '') not in
       ('', 'negotiated_price', 'negotiated_discount', 'promo', 'list', 'manual', 'none') then
    v_missing := v_missing || (v_pre || 'price_source');
  end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'requested_on', public.document_day(p_line ->> 'requested_on'))));
$o$,
    $n$    'requested_on', public.document_day(p_line ->> 'requested_on'),
    'price_source', nullif(p_line ->> 'price_source', ''))));
$n$);
  if v_def is null then raise exception '1266: customer_quote_line_clean anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the quote's save: the same rule on the quote's date, in the business's currency
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)'::regprocedure),
    $o$  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
$o$,
    $n$  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
  -- every line that is not a typed price takes the configured one on the quote's date
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb),
                                          v_on, null, null, null);
$n$);
  if v_def is null then raise exception '1266: save_customer_quote_draft_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the confirmation and the sending: a price that moved since the draft was saved is seen before it is binding
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id,
$o$,
    $n$  perform public.document_prices_current(p_workspace_id, v_o.subject_member_id, v_rev.lines, v_rev.ordered_on,
                                         v_rev.header ->> 'currency', v_o.returns_order_id::text, v_o.id);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id,
$n$);
  if v_def is null then raise exception '1266: confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.send_customer_quote_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_q.subject_member_id,
$o$,
    $n$  perform public.document_prices_current(p_workspace_id, v_q.subject_member_id, v_rev.lines, v_rev.issued_on, null, null, null);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_q.subject_member_id,
$n$);
  if v_def is null then raise exception '1266: send_customer_quote_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the readers: where each line's price comes from, read from the lines as entered, which every revision keeps
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$        'line_dates', public.customer_order_line_dates(o, r),
$o$,
    $n$        'line_dates', public.customer_order_line_dates(o, r),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the draft's lines whose price the customer accepted, which no save works out again
        'accepted_lines', case when r.status = 'draft'
          then public.document_lines_accepted(o.workspace_id, r.lines, o.returns_order_id::text, o.id,
                                              public.customer_order_revision_currency(r)) else '[]'::jsonb end,
$n$);
  if v_def is null then raise exception '1266: customer_order_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure),
    $o$        'line_numbers', public.document_line_numbers(r.lines),
$o$,
    $n$        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
$n$);
  if v_def is null then raise exception '1266: customer_quote_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1266);
