-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (six columns, six internal functions and one command; the readers and writers of quotes, orders and deliveries keep their
--  signatures and answer one key more. An app of the last release saves and delivers as before: a line it saves keeps the
--  address it had, and it is refused only where it puts lines to different addresses into one delivery.)
--
-- Where each line of a quote and of an order goes, and where a delivery went.
--   * Line key delivery_address, kept in 'delivered' and on goods only: a copy of the address chosen for the line, the
--     customer's own or a saved one, as it stood then. It wins over the document's; a line without one goes with it. It is
--     sent as a choice, {"source": "customer"} or {"source": "saved", "address_id": ...}; a copy sent back changes nothing,
--     a line that does not name the key keeps what it has, and null takes it away. A quote gives it to its order.
--   * line_addresses, on each revision a reader answers: the address of each line that says its own, by its identity.
--   * goods_deliveries.delivery_mode and ship_to: how the goods of a delivery changed hands and the address they went to,
--     as the document confirmed them. A delivery from before has neither, which reads as not said.
--   * One delivery goes to one address. An order without partial delivery leaves in one delivery to each address.
--   * goods_deliveries.carrier_name and tracking_code, said later by set_delivery_tracking_v1; the order's history shows it.
-- The address of a line and of a delivery is part of the document, as the document's own is: it leaves with the business's
-- records export and stays when the customer's own addresses are erased.
-- Refusals: DKQ06 line_N_delivery_address, an address that is not the customer's; DKJ07, lines to different addresses (their
-- ids); DKJ08 carrier_name, tracking_code, a word too long or not one line; DKJ09, no such delivery.

-- ── the delivery ────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (issuers and who reads the finances, who read the document the address is copied from; written
-- only by deliver_goods_v1 and set_delivery_tracking_v1)
alter table public.goods_deliveries
  add column delivery_mode text check (delivery_mode in ('as_is', 'counter', 'pickup', 'delivered')),
  add column ship_to jsonb check (jsonb_typeof(ship_to) = 'object'),
  add column carrier_name text check (char_length(carrier_name) between 1 and 80),
  add column tracking_code text check (char_length(tracking_code) between 1 and 64),
  add column tracked_at timestamptz,
  add column tracked_by_member_id uuid;

-- ── the address of a line ───────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_choice] is an address as a line may send it: none, the customer's own, or a saved one by its identity. The
-- other parts of a copy may stand beside it, because an app sends a line back as it read it; nothing reads them.
create or replace function public.document_address_choice_valid(p_choice jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select case coalesce(jsonb_typeof(p_choice), 'null')
    when 'null' then true
    when 'object' then
      p_choice - array['source', 'address_id', 'label', 'recipient', 'street', 'postal_code', 'city', 'subdivision',
                       'country_code', 'phone', 'note'] = '{}'::jsonb
      and case p_choice ->> 'source'
            when 'customer' then p_choice ->> 'address_id' is null
            when 'saved' then coalesce(p_choice ->> 'address_id'
              ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$', false)
            else false end
    else false end;
$fn$;
revoke execute on function public.document_address_choice_valid(jsonb) from public, anon, authenticated;

-- [p_lines], the cleaned lines of a document of [p_header], each with the address it keeps. [p_sent]: the lines as the
-- caller sent them, in the same order; [p_stored]: the lines the document had. A chosen address is copied from the
-- customer's record as the document's own is; one that is not the customer's is refused (DKQ06).
create or replace function public.document_line_addresses_set(p_workspace_id uuid, p_subject uuid, p_sent jsonb, p_lines jsonb,
  p_stored jsonb, p_header jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx bigint;
  v_sent jsonb;
  v_pick jsonb;
  v_held jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    v_sent := p_sent -> (v_idx::integer - 1);
    v_pick := v_line -> 'delivery_address';
    v_held := null;
    if p_header ->> 'delivery_mode' = 'delivered' and v_line ->> 'supply' = 'goods' then
      select s -> 'delivery_address' into v_held
        from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
       where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id'
       limit 1;
      if not v_sent ? 'delivery_address' then
        v_pick := null;
      elsif v_pick is null then
        v_held := null;
      elsif v_held is not null and v_sent -> 'delivery_address' ? 'street' then
        -- a copy sent back as it was read chooses nothing
        v_pick := null;
      end if;
      -- a stored address without a street is a choice to take again
      if v_pick is null and v_held is not null and not v_held ? 'street' then v_pick := v_held; end if;
      if v_pick is not null then
        begin
          v_held := public.document_addresses_set(p_workspace_id, p_subject,
            jsonb_build_object('delivery_mode', 'delivered', 'addresses', jsonb_build_object('delivery', v_pick)))
            #> '{addresses,delivery}';
        exception when sqlstate 'DKQ06' then
          v_held := null;
        end;
        if v_held is null then
          raise exception 'the goods of a line go to an address of the customer' using errcode = 'DKQ06',
            detail = 'line_' || v_idx || '_delivery_address';
        end if;
      end if;
    end if;
    v_out := v_out || jsonb_build_array((v_line - 'delivery_address')
      || case when v_held is null then '{}'::jsonb else jsonb_build_object('delivery_address', v_held) end);
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.document_line_addresses_set(uuid, uuid, jsonb, jsonb, jsonb, jsonb)
  from public, anon, authenticated;

-- The address of each of [p_lines] that says its own, by the line's identity.
create or replace function public.document_line_addresses(p_lines jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', e -> 'delivery_address'), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null and jsonb_typeof(e -> 'delivery_address') = 'object';
$fn$;
revoke execute on function public.document_line_addresses(jsonb) from public, anon, authenticated;

-- Where the goods of [p_line] go in a document of [p_header]: the line's own address, else the document's; null when the
-- goods are not delivered or no address is said.
create or replace function public.document_line_destination(p_header jsonb, p_line jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select case when p_header ->> 'delivery_mode' = 'delivered'
              then coalesce(p_line -> 'delivery_address', p_header #> '{addresses,delivery}') end;
$fn$;
revoke execute on function public.document_line_destination(jsonb, jsonb) from public, anon, authenticated;

-- What of [p_address] makes it another place than a second one: all it says to whoever brings the goods, not how it was
-- chosen. No address is a place of its own.
create or replace function public.document_address_place(p_address jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(p_address - 'source' - 'address_id' - 'label', '{}'::jsonb);
$fn$;
revoke execute on function public.document_address_place(jsonb) from public, anon, authenticated;

-- Whether a document of [p_header] and [p_lines] delivers goods and says no address for one of its goods lines.
-- restates 1291
create or replace function public.document_delivery_address_missing(p_header jsonb, p_lines jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(p_header ->> 'delivery_mode', '') = 'delivered' and p_header #> '{addresses,delivery}' is null
         and coalesce(p_lines @? '$[*] ? (@.supply == "goods" && !exists(@.delivery_address))', false);
$fn$;
revoke execute on function public.document_delivery_address_missing(jsonb, jsonb) from public, anon, authenticated;

-- Whether goods of a document of [p_header] and [p_lines] go to another country than its customer's, on any line. The VAT
-- follows the customer, so a person has to judge it.
-- restates 1291
create or replace function public.document_tax_place_warning(p_header jsonb, p_lines jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(bool_or(public.document_line_destination(p_header, e) ->> 'country_code'
                          <> p_header #>> '{addresses,invoice,country_code}'), false)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   where e ->> 'supply' = 'goods';
$fn$;
revoke execute on function public.document_tax_place_warning(jsonb, jsonb) from public, anon, authenticated;



create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- customer_quote_line_clean: the key of the line, checked and kept as a choice
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if not public.sales_policies_valid(p_line -> 'policies') then$o$,
    $n$  if not public.document_address_choice_valid(p_line -> 'delivery_address') then
    v_missing := v_missing || (v_pre || 'delivery_address');
  end if;
  if not public.sales_policies_valid(p_line -> 'policies') then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'policies', public.sales_policies_clean(p_line -> 'policies'))));$o$,
    $n$    'policies', public.sales_policies_clean(p_line -> 'policies'),
    -- which address the line's goods go to, as a choice alone; document_line_addresses_set copies the address
    'delivery_address', case when jsonb_typeof(p_line -> 'delivery_address') = 'object' then jsonb_build_object(
      'source', p_line #> '{delivery_address,source}', 'address_id', p_line #> '{delivery_address,address_id}') end)));$n$);
  if v_def is null then
    raise exception '1293: a customer_quote_line_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the documents ───────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1266: 25 of 185 lines change
create or replace function public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date,
  p_buyer_reference text, p_notes text, p_lines jsonb,
  p_header jsonb default null, p_one_time_party jsonb default null,
  p_request_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_lines jsonb;
  v_stored jsonb;
  v_discount_was numeric;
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
            public.document_addresses_set(p_workspace_id, p_subject,
              (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                 from jsonb_each(((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                   || public.document_handover_defaults(p_workspace_id,
                                        coalesce(p_header ->> 'order_type', 'sales')))
                                  - array(select jsonb_object_keys(v_header))) || v_header) e
                where e.value <> 'null'::jsonb)))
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
    v_discount_was := (v_rev.header ->> 'discount_percent')::numeric;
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
      -- the customer's own address was typed with this order, so the order's copy of it is taken again
      if v_rev.header #>> '{addresses,delivery,source}' = 'customer' then
        v_rev.header := v_rev.header || '{"addresses": {"delivery": {"source": "customer"}}}'::jsonb;
      end if;
      -- and so is each line's
      v_stored := (select jsonb_agg(case when e #>> '{delivery_address,source}' = 'customer'
                                         then e || '{"delivery_address": {"source": "customer"}}'::jsonb else e end order by i)
                     from jsonb_array_elements(v_stored) with ordinality t(e, i));
    end if;
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = public.document_addresses_set(p_workspace_id, p_subject, case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end),
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  -- priced only now: the currency the save sent may not be the one the draft is in, and a price is configured in the
  -- business's currency alone. A new order has no stored lines to compare with.
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines,
                                          public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines,
                                                                             v_stored, v_rev.header), v_stored, v_on,
                                          v_rev.header ->> 'currency',
                                          coalesce(p_header ->> 'returns_order_id', v_o.returns_order_id::text), v_o.id,
                                          (v_rev.header ->> 'discount_percent')::numeric, v_discount_was);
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



-- save_customer_quote_draft_v1: the addresses of its lines, copied before they are priced
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)'::regprocedure),
    $o$  -- every line that is not a typed price takes the configured one on the quote's date$o$,
    $n$  v_lines := public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines, v_rev.lines, v_header);
  -- every line that is not a typed price takes the configured one on the quote's date$n$);
  if v_def is null then
    raise exception '1293: the save_customer_quote_draft_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_quote_json: the address of each line that says its own
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure),
    $o$        'line_prices', public.document_line_prices(r.lines),$o$,
    $n$        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),$n$);
  if v_def is null then
    raise exception '1293: the customer_quote_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_order_json: the address of each line that says its own
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$        'line_prices', public.document_line_prices(r.lines),$o$,
    $n$        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),$n$);
  if v_def is null then
    raise exception '1293: a customer_order_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the deliveries ──────────────────────────────────────────────────────────────────────────────────────────────────
-- How the goods of [p_lines] ({line_id}) change hands on a delivery from the source, and the one address they go to:
-- {delivery_mode, ship_to}, each only when the document says it. An invoice says what its order or its quote says. Lines to
-- different addresses are refused, with their ids (DKJ07).
create or replace function public.goods_delivery_destination(p_workspace_id uuid, p_source_kind text, p_source_id uuid,
  p_lines jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_order uuid := case when p_source_kind = 'order' then p_source_id end;
  v_quote uuid := case when p_source_kind = 'quote' then p_source_id end;
  v_header jsonb;
  v_lines jsonb;
  v_places integer;
  v_ids text;
  v_to jsonb;
begin
  if p_source_kind = 'invoice' then
    select i.order_id into v_order from public.customer_order_invoicings i
     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id;
    select c.quote_id into v_quote from public.customer_quote_conversions c
     where c.workspace_id = p_workspace_id and c.invoice_id = p_source_id;
  end if;
  if v_order is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order and r.status = 'confirmed' and r.superseded_at is null;
  elsif v_quote is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_quote;
  end if;
  select count(distinct public.document_address_place(x.address)), string_agg(x.line_id, ',' order by x.line_id),
         (array_agg(x.address order by x.line_id))[1]
    into v_places, v_ids, v_to
    from (select e ->> 'line_id' as line_id, public.document_line_destination(v_header, e) as address
            from jsonb_array_elements(coalesce(v_lines, '[]'::jsonb)) e
           where e ->> 'line_id' in (select lower(s ->> 'line_id') from jsonb_array_elements(p_lines) s)) x;
  if v_places > 1 then
    raise exception 'one delivery goes to one address' using errcode = 'DKJ07', detail = v_ids;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('delivery_mode', v_header ->> 'delivery_mode', 'ship_to', v_to));
end;
$fn$;
revoke execute on function public.goods_delivery_destination(uuid, text, uuid, jsonb) from public, anon, authenticated;

-- restates 1283
create or replace function public.order_delivery_policy_check(p_order_id uuid, p_lines jsonb)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_due jsonb;
  v_part text;
  v_missing text;
begin
  select public.customer_order_delivery(o) -> 'lines' into v_due from public.customer_orders o where o.id = p_order_id;
  with due as (
    select d.line_id, d."left", d.allowed, d.together, w.quantity, t.place
      from jsonb_to_recordset(coalesce(v_due, '[]'::jsonb))
             as d (line_id text, "left" numeric, allowed boolean, together boolean)
      left join (select nullif(e ->> 'line_id', '')::uuid::text as line_id, nullif(e ->> 'quantity', '')::numeric as quantity
                   from jsonb_array_elements(p_lines) e) w on w.line_id = d.line_id
      left join (select e ->> 'line_id' as line_id,
                        public.document_address_place(public.document_line_destination(r.header, e)) as place
                   from public.customer_order_revisions r cross join lateral jsonb_array_elements(r.lines) e
                  where r.order_id = p_order_id and r.status = 'confirmed' and r.superseded_at is null) t
        on t.line_id = d.line_id
     where d."left" > 0
  )
  select min(due.line_id || ':' || trim_scale(due."left")::text)
           filter (where not due.allowed and due.quantity > 0 and due.quantity < due."left"),
         string_agg(due.line_id || ':' || trim_scale(due."left")::text, ',' order by due.line_id)
           filter (where due.together and due.quantity is null
                     -- a line to an address this delivery does not go to leaves on a delivery of its own
                     and (due.place in (select a.place from due a where a.quantity is not null)
                          or not exists (select 1 from due a where a.quantity is not null)))
    into v_part, v_missing
    from due;
  if v_part is not null then
    raise exception 'a line without partial delivery leaves whole' using errcode = 'DKJ05', detail = v_part;
  end if;
  if v_missing is not null then
    raise exception 'an order without partial delivery leaves in one delivery' using errcode = 'DKJ06', detail = v_missing;
  end if;
end;
$fn$;
revoke execute on function public.order_delivery_policy_check(uuid, jsonb) from public, anon, authenticated;

-- deliver_goods_v1: the address the delivery goes to, one for all its lines and kept with it
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_out jsonb := '[]'::jsonb;$o$,
    $n$  v_out jsonb := '[]'::jsonb;
  v_went jsonb;$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id)$o$,
    $n$  -- one delivery goes to one address, which it keeps as the document confirmed it
  v_went := public.goods_delivery_destination(p_workspace_id, p_source_kind, p_source_id, p_lines);
  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id,
                                       delivery_mode, ship_to)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id);$o$,
    $n$  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id,
          v_went ->> 'delivery_mode', v_went -> 'ship_to');$n$);
  if v_def is null then
    raise exception '1293: a deliver_goods_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- Who carries the delivery [p_delivery_id] and the code it is followed by, for whoever may write orders; a blank or null
-- word takes it away. The same said again changes nothing, so a retry after a lost answer is safe without a request id.
create or replace function public.set_delivery_tracking_v1(p_workspace_id uuid, p_delivery_id uuid, p_carrier_name text,
  p_tracking_code text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_carrier text := nullif(btrim(coalesce(p_carrier_name, '')), '');
  v_code text := nullif(btrim(coalesce(p_tracking_code, '')), '');
  v_row public.goods_deliveries;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  if char_length(v_carrier) > 80 or v_carrier ~ '[[:cntrl:]]' then
    raise exception 'the carrier is a name of up to 80 characters' using errcode = 'DKJ08', detail = 'carrier_name';
  end if;
  if char_length(v_code) > 64 or v_code ~ '[[:cntrl:]]' then
    raise exception 'the tracking code has up to 64 characters' using errcode = 'DKJ08', detail = 'tracking_code';
  end if;
  select * into v_row from public.goods_deliveries d
   where d.id = p_delivery_id and d.workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown delivery' using errcode = 'DKJ09';
  end if;
  if v_row.carrier_name is distinct from v_carrier or v_row.tracking_code is distinct from v_code then
    update public.goods_deliveries
       set carrier_name = v_carrier, tracking_code = v_code, tracked_at = now(), tracked_by_member_id = v_actor.id
     where id = v_row.id;
  end if;
  return jsonb_build_object('delivery_id', v_row.id, 'carrier_name', v_carrier, 'tracking_code', v_code);
end;
$fn$;
revoke execute on function public.set_delivery_tracking_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.set_delivery_tracking_v1(uuid, uuid, text, text) to authenticated;

-- restates 1278
create or replace function public.customer_order_events(o customer_orders)
returns table(kind text, at timestamp with time zone, rank integer, id uuid, member_id uuid, revision integer, reason text, delivery_id uuid, invoice_id uuid, invoice_number text) language sql stable set search_path = public as $fn$
  -- the creation and an amendment are stamped with the account that wrote the row: its member here
  select 'created', o.created_datetime, 0, o.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = o.created_by_user limit 1),
         1, null::text, null::uuid, null::uuid, null::text
  union all
  select 'amended', r.created_datetime, 2 * r.revision - 1, r.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = r.created_by_user limit 1),
         r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.revision > 1
  union all
  select 'confirmed', r.confirmed_at, 2 * r.revision, r.id, r.confirmed_by_member_id, r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.status = 'confirmed'
  union all
  select 'delivered', d.delivered_at, 1000000, d.id, d.delivered_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id
  union all
  -- the newest word on who carries a delivery and its code
  select 'tracked', d.tracked_at, 1000001, d.id, d.tracked_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id and d.tracked_at is not null
  union all
  select 'invoiced', i.invoiced_at, 2000000, i.invoice_id, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
    from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
   where i.order_id = o.id
  union all
  select 'cancelled', o.cancelled_at, 3000000, o.id, o.cancelled_by_member_id, null, o.cancel_reason, null, null, null
   where o.cancelled_at is not null;
$fn$;
revoke execute on function public.customer_order_events(public.customer_orders) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1293);
