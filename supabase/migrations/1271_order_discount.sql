-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new header key of an order, one new key of a line's price, one more argument of order_line_price_v1 with a
--  default. An app of the last release sends no discount: the stored one stays, and its lines keep what is stored.)
--
-- A discount on the order, in percent, that stands in place of what was negotiated with the customer.
--
-- The header key discount_percent (null or 0 to 100, at most two decimals, kept as decimal text) is frozen with the
-- header at the confirmation and copied by an amendment, as every header key.
--   * While it is set, each line with a configured price costs its list price less that percentage, rounded to the
--     currency's smallest unit: price_source order_discount, with the percentage and the list price. The customer's
--     negotiated price or percentage is not applied, also when it is lower; the line keeps what it would have been as
--     negotiated_unit_price, for the seller to see. A promotion is not applied either.
--   * It is worked out from the list price every time, never from a discounted one, so it counts once however often the
--     draft is saved, confirmed or amended.
--   * A typed price, a line that sells nothing of the catalogue (a charge) and a line with no price configured stay.
--   * An amendment keeps the confirmed prices while the discount is the confirmed one. Setting, changing or clearing it
--     prices the lines again; cleared, they take the configured prices of the day.
--   * Above the setting sales.max_order_discount_percent it is refused (DKQ14, the detail discount_percent:<maximum>),
--     at the save and at the confirmation, unless it is the discount the order was already confirmed with.
-- A quote has no such discount: its save and its sending call the same functions without one.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sales.max_order_discount_percent', 'int', '100'::jsonb, 0, 100, '', 'billing', array['workspace'], 'workspaceSettings', null, true, null, 'the discount on a sales order', 'The largest discount, in percent, that may be given on a whole sales order. 100 sets no limit; 0 allows none. A larger one is refused, except the one an order was already confirmed with.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the price of a line under the order's discount ──────────────────────────────────────────────────────────────────
-- What document_line_price answers, on an order with the discount [p_discount] in percent (null: none): the list price
-- less that percentage, with negotiated_unit_price, the price the customer's agreement would have given (null when none
-- would). Without a configured price there is nothing to take it from, and the answer is the same.
create or replace function public.order_line_price(p_workspace_id uuid, p_member_id uuid, p_item_id uuid,
  p_variant_id uuid, p_unit text, p_on date, p_currency text, p_discount numeric)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_price jsonb := public.document_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit, p_on, p_currency);
  v_digits integer;
begin
  if p_discount is null or v_price ->> 'list_unit_price' is null then
    return v_price;
  end if;
  -- a price is configured in the business's currency only
  select public.currency_minor_digits(w.currency_code) into v_digits from public.workspaces w where w.id = p_workspace_id;
  return v_price || jsonb_build_object(
    'unit_price', trim_scale(round((v_price ->> 'list_unit_price')::numeric * (100 - p_discount) / 100, v_digits))::text,
    'discount_percent', trim_scale(p_discount)::text, 'agreed_from', null, 'source', 'order_discount',
    'negotiated_unit_price', case when v_price ->> 'source' in ('negotiated_price', 'negotiated_discount')
                                  then v_price -> 'unit_price' end);
end
$fn$;
revoke execute on function public.order_line_price(uuid, uuid, uuid, uuid, text, date, text, numeric)
  from public, anon, authenticated;

-- The configured price as the editor of a quote or an order asks for it, before the line is saved: order_line_price
-- for whoever writes those documents, with the order's discount [p_discount_percent] (null: none, and on a quote).
-- [p_quantity] is part of the question and changes no price: the business configures none by quantity.
drop function if exists public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text);
create or replace function public.order_line_price_v1(p_workspace_id uuid, p_member_id uuid, p_item_id uuid,
  p_variant_id uuid, p_unit text, p_quantity numeric, p_on_date date, p_currency text,
  p_discount_percent numeric default null)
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
  if p_discount_percent < 0 or p_discount_percent > 100 or p_discount_percent <> round(p_discount_percent, 2) then
    raise exception 'a discount is a percentage with at most two decimals' using errcode = 'DKQ06', detail = 'discount_percent';
  end if;
  return public.order_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit,
    coalesce(p_on_date, public.workspace_today(p_workspace_id)), p_currency, p_discount_percent);
end
$fn$;
revoke execute on function public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text, numeric)
  from public, anon;
grant execute on function public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text, numeric)
  to authenticated, service_role;

-- Refuses (DKQ14) the discount in [p_header] of order [p_order] above the most the business allows. The one the order
-- is confirmed with stays allowed after the business lowered its maximum, so an amendment about something else passes.
create or replace function public.customer_order_discount_check(p_workspace_id uuid, p_order uuid, p_header jsonb)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_discount numeric := (p_header ->> 'discount_percent')::numeric;
  v_most numeric;
begin
  if v_discount is null then
    return;
  end if;
  v_most := (public.setting_value(p_workspace_id, 'sales.max_order_discount_percent') #>> '{}')::numeric;
  if v_discount > v_most and not exists (
       select 1 from public.customer_order_revisions r
        where r.order_id = p_order and r.status = 'confirmed' and r.superseded_at is null
          and (r.header ->> 'discount_percent')::numeric = v_discount) then
    raise exception 'the discount on the order is above the most the business allows' using errcode = 'DKQ14',
      detail = 'discount_percent:' || v_most;
  end if;
end
$fn$;
revoke execute on function public.customer_order_discount_check(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── the lines of a document ─────────────────────────────────────────────────────────────────────────────────────────
-- The price keys of the line order line [p_line] repeats, as the customer accepted them: the quote line its origin
-- names, or the line of the same identity in force in the order itself ([p_order], when it is amended) or, on a return
-- order, in the order [p_returns] it takes back from. Null when there is none, when the line's item, variant, unit,
-- price, source or, when it states one, percentage is no longer that line's, or when it was accepted in another currency than [p_currency] (null: the
-- business's).
create or replace function public.document_line_agreed(p_workspace_id uuid, p_line jsonb, p_source text, p_returns text,
  p_order uuid, p_currency text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_strip_nulls(jsonb_build_object('price_source', a.e -> 'price_source',
           'list_unit_price', a.e -> 'list_unit_price', 'discount_percent', a.e -> 'discount_percent',
           'agreed_from', a.e -> 'agreed_from', 'negotiated_unit_price', a.e -> 'negotiated_unit_price'))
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
     -- two percentages may round to one price: the line must have been priced by the accepted one
     and (p_line ->> 'discount_percent' is null or a.e ->> 'discount_percent' = p_line ->> 'discount_percent')
     and public.document_line_price_facts(a.e) = public.document_line_price_facts(p_line)
   limit 1;
$fn$;
revoke execute on function public.document_line_agreed(uuid, jsonb, text, text, uuid, text) from public, anon, authenticated;

drop function if exists public.document_lines_priced(uuid, uuid, jsonb, jsonb, jsonb, date, text, text, uuid);
-- The cleaned lines [p_lines] of a quote's or an order's save, each with its price and where it comes from. [p_sent] are
-- the lines as sent, in the same order, and [p_stored] the draft's lines before; the rest is document_line_price's
-- question, with the order [p_order] a draft amends or drafts (null: a new one, or a quote). A line sent as manual keeps
-- the price typed; one sent with another word keeps the price the customer accepted for it, else takes the configured
-- price, or keeps the typed one as none where nothing is configured. A line that says nothing keeps its stored source
-- while nothing its price was given for changed, else it is a typed price: an app that does not know the key never has
-- a price it shows replaced by another.
-- [p_discount] is the discount on the order (null: none, and always none on a quote) and [p_discount_was] the one the
-- draft had before this save. While they are the same, accepted prices are kept as ever; when they differ, the seller
-- asked for other prices, so every line but a typed one is priced again, always from its list price.
create or replace function public.document_lines_priced(p_workspace_id uuid, p_member_id uuid, p_sent jsonb, p_lines jsonb,
  p_stored jsonb, p_on date, p_currency text, p_returns text, p_order uuid,
  p_discount numeric default null, p_discount_was numeric default null)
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
    v_line := v_line - array['price_source', 'list_unit_price', 'discount_percent', 'agreed_from',
                             'negotiated_unit_price'];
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
      if p_discount is not distinct from p_discount_was
         and (v_had is null or (v_same and v_had ->> 'price_source' = v_source)) then
        v_agreed := public.document_line_agreed(p_workspace_id,
                                                v_line || jsonb_strip_nulls(jsonb_build_object(
                                                  'discount_percent', v_had -> 'discount_percent')),
                                                v_source, p_returns,
                                                case when v_had is not null then p_order end, p_currency);
      end if;
      if v_agreed is not null then
        v_line := v_line || v_agreed;
      else
        v_price := public.order_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                           v_line #>> '{unit,code}', p_on, p_currency, p_discount);
        v_line := v_line || case when (v_price ->> 'found')::boolean then jsonb_strip_nulls(jsonb_build_object(
            'unit_price', v_price -> 'unit_price', 'basis', v_price -> 'basis', 'base_quantity', '1',
            'price_source', v_price -> 'source', 'list_unit_price', v_price -> 'list_unit_price',
            'discount_percent', v_price -> 'discount_percent', 'agreed_from', v_price -> 'agreed_from',
            'negotiated_unit_price', v_price -> 'negotiated_unit_price'))
          else jsonb_build_object('price_source', 'none') end;
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return v_out;
end
$fn$;
revoke execute on function public.document_lines_priced(uuid, uuid, jsonb, jsonb, jsonb, date, text, text, uuid,
  numeric, numeric) from public, anon, authenticated;

drop function if exists public.document_prices_current(uuid, uuid, jsonb, date, text, text, uuid);
-- Refuses (DKQ13) the stored lines [p_lines] of a document about to be confirmed or sent when the configured price of
-- one is no longer the price saved, naming each with both prices, line_<n>_unit_price:<saved>:<now>, the last empty
-- when nothing is configured any more. Typed prices and those the customer accepted, the confirmed ones of the order
-- [p_order] among them, are not judged; the others are priced with the order's discount [p_discount] (null: none). Nor
-- is a document in another currency than the business's, which its own rule refuses.
create or replace function public.document_prices_current(p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_on date,
  p_currency text, p_returns text, p_order uuid, p_discount numeric default null)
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
    v_price := public.order_line_price(p_workspace_id, p_member_id, v_item, (v_line ->> 'variant_id')::uuid,
                                       v_line #>> '{unit,code}', p_on, p_currency, p_discount);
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
revoke execute on function public.document_prices_current(uuid, uuid, jsonb, date, text, text, uuid, numeric)
  from public, anon, authenticated;

-- Where the price of each line of [p_lines] comes from, by the line's identity: {source, list_unit_price,
-- discount_percent, agreed_from, negotiated_unit_price}, the last on a line under the order's discount only. A line saved
-- before the sources were kept has a typed price when it names an item, else none.
create or replace function public.document_line_prices(p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_strip_nulls(jsonb_build_object(
           'source', coalesce(e ->> 'price_source',
                              case when coalesce(e ->> 'item_id', e ->> 'service_id') is null then 'none' else 'manual' end),
           'list_unit_price', e -> 'list_unit_price', 'discount_percent', e -> 'discount_percent',
           'agreed_from', e -> 'agreed_from', 'negotiated_unit_price', e -> 'negotiated_unit_price'))), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null;
$fn$;
revoke execute on function public.document_line_prices(jsonb) from public, anon, authenticated;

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
  -- the line cleaner: an app sends back the source it was given
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure),
    $o$('', 'negotiated_price', 'negotiated_discount', 'promo', 'list', 'manual', 'none')$o$,
    $n$('', 'negotiated_price', 'negotiated_discount', 'order_discount', 'promo', 'list', 'manual', 'none')$n$);
  if v_def is null then raise exception '1271: customer_quote_line_clean anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the header cleaner: the discount, a number or its decimal text, kept as text without trailing zeros
  v_def := pg_get_functiondef('public.customer_order_header_clean(uuid, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  -- the contact: what the copy holds, each part$o$,
    $n$  -- the pattern says the whole rule, 0 to 100 with at most two decimals, so nothing else is ever read as a number
  if coalesce(p_header -> 'discount_percent', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'discount_percent') not in ('number', 'string')
          or (p_header ->> 'discount_percent') !~ '^(100(\.0{1,2})?|[0-9]{1,2}(\.[0-9]{1,2})?)$') then
    raise exception 'the discount on an order is 0 to 100 percent with at most two decimals' using errcode = 'DKQ06',
      detail = 'discount_percent';
  end if;
  -- the contact: what the copy holds, each part$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$- 'payment_method' - 'contact') loop$o$,
    $n$- 'payment_method' - 'contact' - 'discount_percent') loop$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  return p_header - 'order_type' - 'returns_order_id' - 'project_id';$o$,
    $n$  return (p_header - 'order_type' - 'returns_order_id' - 'project_id')
         || case when p_header ->> 'discount_percent' is null then '{}'::jsonb
                 else jsonb_build_object('discount_percent', trim_scale((p_header ->> 'discount_percent')::numeric)::text) end;$n$);
  if v_def is null then raise exception '1271: customer_order_header_clean anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the order's save: its discount is judged and its lines are priced with it, and again when it changed
  v_def := pg_get_functiondef('public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_stored jsonb;
$o$, $n$  v_stored jsonb;
  v_discount_was numeric;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    v_stored := v_rev.lines;
$o$, $n$    v_stored := v_rev.lines;
    v_discount_was := (v_rev.header ->> 'discount_percent')::numeric;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  -- priced only now: the currency$o$,
    $n$  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  -- priced only now: the currency$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_o.returns_order_id::text), v_o.id);$o$,
    $n$v_o.returns_order_id::text), v_o.id,
                                          (v_rev.header ->> 'discount_percent')::numeric, v_discount_was);$n$);
  if v_def is null then raise exception '1271: save_customer_order_draft_v1 anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the confirmation: the maximum may have been lowered since the save, and the prices are judged with the discount
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  perform public.document_prices_current(p_workspace_id, v_o.subject_member_id, v_rev.lines, v_rev.ordered_on,
                                         v_rev.header ->> 'currency', v_o.returns_order_id::text, v_o.id);
$o$,
    $n$  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  perform public.document_prices_current(p_workspace_id, v_o.subject_member_id, v_rev.lines, v_rev.ordered_on,
                                         v_rev.header ->> 'currency', v_o.returns_order_id::text, v_o.id,
                                         (v_rev.header ->> 'discount_percent')::numeric);
$n$);
  if v_def is null then raise exception '1271: confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1271);
