-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one setting, five internal functions; the readers and writers of quotes and orders keep their signatures and answer one
--  key more. An app of the last release saves quotes and orders as before; in a business that delivers its goods a new one
--  takes the business's way of handing over, so an order in 'delivered' of a customer without any address is refused at
--  its confirmation until the customer has one.)
--
-- How the goods of a quote and of an order change hands, and where they go.
--   * Two header keys of a quote and of an order: delivery_mode (as_is: they stay where they are; counter: handed over at
--     the counter; pickup: the customer collects them; delivered: they are brought to an address) and addresses, kept in
--     delivered only: the customer's own address (invoice) and the one the goods go to (delivery), both as they stood when
--     they were taken. A revision from before has neither, which reads as not said.
--   * A caller chooses an address, it never writes one: {"delivery": {"source": "customer"}} or {"delivery": {"source":
--     "saved", "address_id": ...}}. Without a choice the customer's default delivery address is taken, else its own. What
--     was taken stays until somebody chooses again; a draft that has none takes one at its next save.
--   * sales.default_delivery_mode: the way a new quote or order takes where the business delivers goods (goodsDelivery). A
--     retail order is handed over at the counter; a return order, which moves no goods, takes none.
--   * A quote gives both to its order as it holds them.
--   * tax_place_warning, on each revision a reader answers: goods go to another country than the customer's. The VAT is the
--     customer's either way, and so is the address on the invoice.
-- The addresses of a document are part of it, as its contact is: they leave with the business's records export and stay
-- when the customer's own addresses are erased.
-- Refusals: DKQ06 delivery_mode, addresses, delivery_address (what the header may not say); DKQ15 delivery_address, a
-- confirmation in delivered of goods without an address.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sales.default_delivery_mode', 'enum', '"delivered"'::jsonb, null, null, '', 'billing', array['workspace'], 'workspaceSettings', null, true, '["as_is","counter","pickup","delivered"]'::jsonb, 'document_handover_defaults', 'How the goods of a new quote or order change hands when it does not say so itself, in a business that delivers goods: as_is, they stay where they are; counter, handed over at the counter; pickup, collected by the customer; delivered, brought to an address. A retail order is always handed over at the counter first.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the two keys ────────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_header] as a caller sent it, checked for what it says of the handover: a way that is not one of the four is refused,
-- and so are addresses that are not the choice of one (DKQ06). A key sent as null takes it away. Addresses sent back as
-- they were answered (they hold the invoice's) choose nothing and are left out, so the stored ones stay: an app sends the
-- header keys it does not know as it read them.
create or replace function public.document_handover_clean(p_header jsonb)
returns jsonb language plpgsql immutable set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_sent jsonb := nullif(p_header -> 'addresses', 'null'::jsonb);
  v_choice jsonb := p_header #> '{addresses,delivery}';
  v_ok boolean;
begin
  if coalesce(p_header -> 'delivery_mode', 'null'::jsonb) not in
       ('null'::jsonb, '"as_is"'::jsonb, '"counter"'::jsonb, '"pickup"'::jsonb, '"delivered"'::jsonb) then
    raise exception 'goods change hands as they are, at the counter, by pick-up or delivered' using errcode = 'DKQ06',
      detail = 'delivery_mode';
  end if;
  if v_sent is null then return p_header; end if;
  if jsonb_typeof(v_sent) = 'object' and v_sent ? 'invoice' then return p_header - 'addresses'; end if;
  -- an address is chosen, never written: a text sent beside the choice would be a second truth about the customer
  v_ok := jsonb_typeof(v_sent) = 'object' and jsonb_typeof(v_choice) is not distinct from 'object';
  if v_ok then
    v_ok := v_sent - 'delivery' = '{}'::jsonb and v_choice - 'source' - 'address_id' = '{}'::jsonb
            and case v_choice ->> 'source'
                  when 'customer' then v_choice ->> 'address_id' is null
                  when 'saved' then coalesce(v_choice ->> 'address_id' ~ v_uuid, false)
                  else false end;
  end if;
  if not v_ok then
    raise exception 'a document chooses the customer''s own address or one of its saved ones' using errcode = 'DKQ06',
      detail = 'addresses';
  end if;
  return p_header;
end;
$fn$;
revoke execute on function public.document_handover_clean(jsonb) from public, anon, authenticated;

-- The way a new document of [p_workspace_id] takes when it names none, as the header key; nothing where the business does
-- not deliver goods, and nothing for a return order, which moves none. [p_order_type]: the kind of the order, sales for a
-- quote.
create or replace function public.document_handover_defaults(p_workspace_id uuid, p_order_type text)
returns jsonb language sql stable set search_path = public as $fn$
  select case
    when p_order_type = 'return' or public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then '{}'::jsonb
    when p_order_type = 'retail' then '{"delivery_mode": "counter"}'::jsonb
    else jsonb_build_object('delivery_mode', public.setting_value(p_workspace_id, 'sales.default_delivery_mode'))
  end;
$fn$;
revoke execute on function public.document_handover_defaults(uuid, text) from public, anon, authenticated;

-- [p_header], a document's header as it is about to be stored, with the addresses it keeps: none unless the goods are
-- delivered; the ones already taken (they hold the invoice's, which no caller can send); else the address chosen, or
-- the customer's default for a delivery, or its own, copied as it stands beside the customer's own. No key when the
-- customer has no address either. An address that is not the customer's, or is archived, is refused (DKQ06).
create or replace function public.document_addresses_set(p_workspace_id uuid, p_subject uuid, p_header jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_choice jsonb := p_header #> '{addresses,delivery}';
  v_country text;
  v_party jsonb;
  v_own jsonb;
  v_row public.customer_addresses;
begin
  if (p_header ->> 'delivery_mode') is distinct from 'delivered' then return p_header - 'addresses'; end if;
  if p_header #> '{addresses,invoice}' is not null then return p_header; end if;
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  -- where the invoice reads the customer's address: the billing party, the person's profile, the managed identity
  v_party := coalesce(public.billing_party_buyer(p_workspace_id, p_subject),
    (select to_jsonb(p) from public.profiles p join public.members m on m.user_id = p.id
      where m.id = p_subject and m.workspace_id = p_workspace_id),
    (select mi.identity from public.managed_identities mi join public.members m on m.id = mi.member_id
      where m.id = p_subject and m.workspace_id = p_workspace_id), '{}'::jsonb);
  v_own := '{"street": "", "postal_code": "", "city": "", "subdivision": "", "country_code": ""}'::jsonb
           || public.postal_address_clean(v_party);
  -- a profile from before the address had fields holds it as one text
  if v_own ->> 'street' = '' and v_own ->> 'postal_code' = '' and v_own ->> 'city' = '' then
    v_own := v_own || jsonb_build_object('street', btrim(coalesce(v_party ->> 'address', '')));
  end if;
  -- an address without a country is in the business's, as on the invoice
  v_own := v_own || jsonb_build_object(
    'recipient', coalesce(public.standalone_invoice_buyer(p_workspace_id, p_subject) ->> 'name', ''),
    'country_code', coalesce(nullif(v_own ->> 'country_code', ''), v_country));
  if v_choice ->> 'source' = 'saved' then
    select * into v_row from public.customer_addresses a
     where a.id = (v_choice ->> 'address_id')::uuid and a.workspace_id = p_workspace_id and a.member_id = p_subject
       and a.archived_at is null;
    if v_row.id is null then
      raise exception 'the goods go to an address of the customer' using errcode = 'DKQ06', detail = 'delivery_address';
    end if;
  elsif v_choice is null then
    select * into v_row from public.customer_addresses a
     where a.workspace_id = p_workspace_id and a.member_id = p_subject and a.default_for_delivery;
  end if;
  if v_row.id is null and v_own ->> 'street' = '' and v_own ->> 'postal_code' = '' and v_own ->> 'city' = '' then
    return p_header - 'addresses';
  end if;
  return p_header || jsonb_build_object('addresses', jsonb_build_object('invoice', v_own, 'delivery',
    case when v_row.id is null then v_own || '{"source": "customer"}'::jsonb
         else jsonb_build_object('source', 'saved', 'address_id', v_row.id, 'label', v_row.label,
                'recipient', coalesce(nullif(v_row.recipient, ''), v_own ->> 'recipient'), 'street', v_row.street,
                'postal_code', v_row.postal_code, 'city', v_row.city, 'subdivision', v_row.subdivision,
                'country_code', coalesce(nullif(v_row.country_code, ''), v_country), 'phone', v_row.phone, 'note', v_row.note)
    end));
end;
$fn$;
revoke execute on function public.document_addresses_set(uuid, uuid, jsonb) from public, anon, authenticated;

-- Whether a document of [p_header] and [p_lines] delivers goods and says no address for them.
create or replace function public.document_delivery_address_missing(p_header jsonb, p_lines jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(p_header ->> 'delivery_mode', '') = 'delivered' and p_header #> '{addresses,delivery}' is null
         and coalesce(p_lines @? '$[*] ? (@.supply == "goods")', false);
$fn$;
revoke execute on function public.document_delivery_address_missing(jsonb, jsonb) from public, anon, authenticated;

-- Whether the goods of a document of [p_header] and [p_lines] go to another country than its customer's. The VAT follows
-- the customer, so a person has to judge it.
create or replace function public.document_tax_place_warning(p_header jsonb, p_lines jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(p_header #>> '{addresses,delivery,country_code}' <> p_header #>> '{addresses,invoice,country_code}', false)
         and coalesce(p_lines @? '$[*] ? (@.supply == "goods")', false);
$fn$;
revoke execute on function public.document_tax_place_warning(jsonb, jsonb) from public, anon, authenticated;

-- ── the headers ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1250: 21 of 86 lines change
create or replace function public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_key text;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_contact jsonb := p_header -> 'contact';
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'order_type', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'order_type') <> 'string'
          or (p_header ->> 'order_type') not in ('sales', 'return', 'project', 'retail')) then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  if coalesce(p_header -> 'returns_order_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'returns_order_id') <> 'string' or (p_header ->> 'returns_order_id') !~ v_uuid) then
    raise exception 'the order returned is named by its identity' using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if coalesce(p_header -> 'project_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'project_id') <> 'string' or (p_header ->> 'project_id') !~ v_uuid) then
    raise exception 'the project is named by its identity' using errcode = 'DKQ06', detail = 'project_id';
  end if;
  -- the exact code of the reference: an amount is read with that currency's minor digits, so a code the reference does
  -- not hold could not be read at all
  if coalesce(p_header -> 'currency', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'currency') <> 'string'
          or not exists (select 1 from public.currency_reference c where c.code = p_header ->> 'currency')) then
    raise exception 'an order is in a currency of the reference' using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- a word of the governed list; no method is said as null, never as an empty word, so a stored method is always one
  -- a payment could be recorded by
  if coalesce(p_header -> 'payment_method', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'payment_method') <> 'string'
          or not ((p_header ->> 'payment_method') = any (public.payment_method_ids()))) then
    raise exception 'an order is paid by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  -- the pattern says the whole rule, 0 to 100 with at most two decimals, so nothing else is ever read as a number
  if coalesce(p_header -> 'discount_percent', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'discount_percent') not in ('number', 'string')
          or (p_header ->> 'discount_percent') !~ '^(100(\.0{1,2})?|[0-9]{1,2}(\.[0-9]{1,2})?)$') then
    raise exception 'the discount on an order is 0 to 100 percent with at most two decimals' using errcode = 'DKQ06',
      detail = 'discount_percent';
  end if;
  -- the contact: what the copy holds, each part of its shape and length, as a contact of the customer would hold it;
  -- the e-mail in the address form the contacts take, so the copy can always be written to
  if coalesce(v_contact, 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(v_contact) <> 'object'
          or exists (select 1 from jsonb_object_keys(v_contact) k where k not in ('contact_id', 'name', 'email', 'phone'))
          or coalesce(jsonb_typeof(v_contact -> 'name'), 'null') <> 'string'
          or char_length(btrim(v_contact ->> 'name')) not between 1 and 120
          or coalesce(jsonb_typeof(v_contact -> 'contact_id'), 'null') not in ('null', 'string')
          or coalesce(v_contact ->> 'contact_id', '') !~ ('(' || v_uuid || ')|^$')
          or coalesce(jsonb_typeof(v_contact -> 'email'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'email', ''))) > 254
          or (btrim(coalesce(v_contact ->> 'email', '')) <> ''
              and btrim(v_contact ->> 'email') !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$')
          or coalesce(jsonb_typeof(v_contact -> 'phone'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'phone', ''))) > 40) then
    raise exception 'an order names its contact by a name, and may give an e-mail and a phone' using errcode = 'DKQ06',
      detail = 'contact';
  end if;
  -- whether parts of the order may be delivered, and charges asked for: each on, off or left to the customer
  if not public.sales_policies_valid(p_header -> 'policies') then
    raise exception 'the policies of an order are the known ones, each on or off' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency'
                                                 - 'payment_method' - 'contact' - 'discount_percent' - 'policies'
                                                 - 'delivery_mode' - 'addresses') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return (p_header - 'order_type' - 'returns_order_id' - 'project_id')
         || case when p_header ->> 'discount_percent' is null then '{}'::jsonb
                 else jsonb_build_object('discount_percent', trim_scale((p_header ->> 'discount_percent')::numeric)::text) end
         || case when p_header ? 'policies'
                 then jsonb_build_object('policies', public.sales_policies_clean(p_header -> 'policies'))
                 else '{}'::jsonb end;
end;
$fn$;
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- customer_quote_header_clean: the same two keys
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_header_clean(uuid, jsonb)'::regprocedure),
    $o$  for v_key in select jsonb_object_keys(p_header - 'requested_on') loop$o$,
    $n$  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  for v_key in select jsonb_object_keys(p_header - 'requested_on' - 'delivery_mode' - 'addresses') loop$n$);
  if v_def is null then
    raise exception '1291: the customer_quote_header_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the drafts ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- save_customer_order_draft_v1: a new order's way of handing over, and the addresses of every save
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb, jsonb, uuid)'::regprocedure),
    $o$            (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
               from jsonb_each((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                - array(select jsonb_object_keys(v_header))) || v_header) e
              where e.value <> 'null'::jsonb))$o$,
    $n$            public.document_addresses_set(p_workspace_id, p_subject,
              (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                 from jsonb_each(((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                   || public.document_handover_defaults(p_workspace_id,
                                        coalesce(p_header ->> 'order_type', 'sales')))
                                  - array(select jsonb_object_keys(v_header))) || v_header) e
                where e.value <> 'null'::jsonb)))$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      perform public.billing_party_save_v1(p_workspace_id, p_subject, v_party);$o$,
    $n$      perform public.billing_party_save_v1(p_workspace_id, p_subject, v_party);
      -- the customer's own address was typed with this order, so the order's copy of it is taken again
      if v_rev.header #>> '{addresses,delivery,source}' = 'customer' then
        v_rev.header := v_rev.header || '{"addresses": {"delivery": {"source": "customer"}}}'::jsonb;
      end if;$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      header = case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end,$o$,
    $n$      header = public.document_addresses_set(p_workspace_id, p_subject, case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end),$n$);
  if v_def is null then
    raise exception '1291: a save_customer_order_draft_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1258: 16 of 105 lines change
create or replace function public.save_customer_quote_draft_v1(p_workspace_id uuid, p_quote_id uuid,
  p_expected_version integer, p_subject uuid, p_issued_on date, p_valid_until date, p_buyer_reference text,
  p_purchase_order text, p_notes text, p_lines jsonb, p_header jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_lines jsonb;
  v_header jsonb;
  v_wanted date;
  v_on date;
  v_until date;
  v_default integer;
  v_max integer;
  v_chk text[];
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_quote_header_clean(p_workspace_id, p_header);
  v_on := coalesce(p_issued_on, public.workspace_today(p_workspace_id));
  -- the business's own validity: the registry's default is the fallback
  v_max := (public.setting_value(p_workspace_id, 'quotes.max_validity_days') #>> '{}')::int;
  v_default := least((public.setting_value(p_workspace_id, 'quotes.default_validity_days') #>> '{}')::int, v_max);
  v_until := coalesce(p_valid_until, v_on + v_default);
  if v_until < v_on or v_until > v_on + v_max then
    raise exception 'the validity is out of range' using errcode = 'DKQ06', detail = 'valid_until';
  end if;
  if p_quote_id is not null then
    select * into v_q from public.customer_quotes
     where id = p_quote_id and workspace_id = p_workspace_id for update;
    if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_q.subject_member_id is distinct from p_subject then
      raise exception 'a quote keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_quote_revisions r
     where r.quote_id = v_q.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the quote first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
  end if;
  -- no header sent keeps the stored one, so a save of an app that knows no header loses no key; a header sent is merged
  -- key by key, and a key sent as null is removed
  v_header := case when p_header is null then coalesce(v_rev.header, '{}'::jsonb)
                   else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                           from jsonb_each(coalesce(v_rev.header, '{}'::jsonb) || v_header) e
                          where e.value <> 'null'::jsonb) end;
  -- a new quote that does not name how its goods change hands takes the business's way; named as null it stays unsaid
  if p_quote_id is null and (p_header ? 'delivery_mode') is not true then
    v_header := public.document_handover_defaults(p_workspace_id, 'sales') || v_header;
  end if;
  v_header := public.document_addresses_set(p_workspace_id, p_subject, v_header);
  -- the quote's day wanted replaces its lines' days, as an order's does
  v_wanted := public.document_day(v_header ->> 'requested_on');
  if v_wanted < v_on then
    raise exception 'the day wanted is before the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if v_wanted > public.document_day_latest(v_on) then
    raise exception 'the day wanted is too far from the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
  -- a line's own day has the same limit, and each line past it is named
  select array_agg('line_' || i || '_requested_on' order by i) into v_chk
    from jsonb_array_elements(v_lines) with ordinality t(e, i)
   where public.document_day(e ->> 'requested_on') > public.document_day_latest(v_on);
  if cardinality(v_chk) > 0 then
    raise exception 'a line is wanted too far from the quote''s date' using errcode = 'DKQ06',
      detail = array_to_string(v_chk, ',');
  end if;
  -- every line that is not a typed price takes the configured one on the quote's date
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb),
                                          v_on, null, null, null);
  v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, coalesce(v_rev.lines, '[]'::jsonb));
  if cardinality(v_chk) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  if p_quote_id is null then
    insert into public.customer_quotes (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_q;
    insert into public.customer_quote_revisions
      (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, header)
    values (v_q.id, p_workspace_id, 1, v_on, v_until, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_purchase_order), ''), coalesce(btrim(p_notes), ''), v_lines, v_header)
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'quote', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('quote') d
    on conflict (workspace_id, journal) do nothing;
  else
    update public.customer_quote_revisions set
      issued_on = v_on, valid_until = v_until,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      purchase_order = coalesce(btrim(p_purchase_order), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines, header = v_header,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  return jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end
$fn$;
revoke execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)
  from public, anon;
grant execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)
  to authenticated;

-- restates 1256
create or replace function public.create_order_from_quote_v1(p_workspace_id uuid, p_quote_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_o public.customer_orders;
  v_new public.customer_order_revisions;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  -- the quote row is the lock: two requests for the same quote meet here
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_o from public.customer_orders o where o.origin_quote_id = v_q.id;
  if v_o.id is not null then
    return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'replayed', true);
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote becomes an order' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.standalone_invoice_drafts d
                 where d.origin_quote_id = v_q.id and d.status = 'issued') then
    raise exception 'this quote was already invoiced' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  insert into public.customer_orders (workspace_id, subject_member_id, origin_quote_id)
  values (p_workspace_id, v_q.subject_member_id, v_q.id)
  returning * into v_o;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          -- the quote's day wanted, unless it is already past on the order's date or beyond the limit from it
          (select d from (select public.document_day(v_rev.header ->> 'requested_on') d) x
            where x.d between public.workspace_today(p_workspace_id)
                          and public.document_day_latest(public.workspace_today(p_workspace_id))),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes,
          public.document_lines_past_dropped(public.customer_order_lines_from_quote(v_rev), public.workspace_today(p_workspace_id)),
          v_rev.payment_term_profile_id,
          -- the quote's way of handing over and its addresses as it holds them; a quote that says no way leaves the
          -- order a new document, which takes the business's
          public.document_addresses_set(p_workspace_id, v_q.subject_member_id,
            public.customer_order_header_defaults(p_workspace_id, v_q.subject_member_id)
            || case when v_rev.header ? 'delivery_mode'
                    then jsonb_build_object('delivery_mode', v_rev.header -> 'delivery_mode')
                    else public.document_handover_defaults(p_workspace_id, 'sales') end
            || case when v_rev.header ? 'addresses'
                    then jsonb_build_object('addresses', v_rev.header -> 'addresses') else '{}'::jsonb end
            || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id))))
  returning * into v_new;
  insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
  select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
    from public.number_sequence_defaults('order') d
  on conflict (workspace_id, journal) do nothing;
  return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'revision', v_new.revision,
                            'version', v_new.draft_version, 'replayed', false);
end
$fn$;
revoke execute on function public.create_order_from_quote_v1(uuid, uuid) from public, anon;
grant execute on function public.create_order_from_quote_v1(uuid, uuid) to authenticated;

-- ── the confirmation ────────────────────────────────────────────────────────────────────────────────────────────────
-- confirm_customer_order_v1: goods to deliver need an address, while the business delivers goods
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$  if v_o.reference is null then$o$,
    $n$  if v_o.order_type <> 'return' and public.document_delivery_address_missing(v_rev.header, v_rev.lines)
     and public.feature_effective(p_workspace_id, 'goodsDelivery') is true then
    raise exception 'the goods are delivered and the order says no address' using errcode = 'DKQ15',
      detail = 'delivery_address';
  end if;
  if v_o.reference is null then$n$);
  if v_def is null then
    raise exception '1291: the confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the answers ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- customer_order_json: the warning of each revision
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$        'header', r.header,
$o$,
    $n$        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
$n$);
  if v_def is null then
    raise exception '1291: the customer_order_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1161
create or replace function public.customer_quote_json(q public.customer_quotes)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'quote_id', q.id, 'subject_id', q.subject_member_id, 'reference', q.reference, 'status', q.status,
    -- derived, never stored: an unaccepted offer past its validity on the business clock
    'expired', q.status = 'sent' and not exists (
      select 1 from public.customer_quote_revisions r
       where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
         and r.valid_until >= public.workspace_today(q.workspace_id)),
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'issued_on', r.issued_on, 'valid_until', r.valid_until,
        'buyer_reference', r.buyer_reference, 'purchase_order', r.purchase_order, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        'lines', case when r.status = 'sent' then r.frozen -> 'lines' else r.lines end,
        -- #4996: each line's number by its identity (a sent revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        'totals', case when r.status = 'sent' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'sent_at', r.sent_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_quote_revisions r where r.quote_id = q.id), '[]'::jsonb),
    'decision', (select jsonb_build_object(
        'decision', d.decision, 'revision', r.revision, 'decided_on', d.decided_on,
        'source', d.source, 'evidence', d.evidence, 'recorded_at', d.recorded_at,
        'recorded_by_issuer', true)
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = q.id),
    'order', (select jsonb_build_object('order_id', o.id, 'reference', o.reference, 'status', o.status)
      from public.customer_orders o where o.origin_quote_id = q.id),
    'conversion', (select jsonb_build_object('invoice_id', c.invoice_id, 'converted_at', c.converted_at)
      from public.customer_quote_conversions c where c.quote_id = q.id));
$fn$;
revoke execute on function public.customer_quote_json(public.customer_quotes) from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1291);
