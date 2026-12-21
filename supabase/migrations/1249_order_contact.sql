-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, customer_contacts, with its commands and its list; one header key, `contact`, which the order's save
--  checks and copies from the contact it names; one reader of the persons an order may name. An app of the last release
--  saves, lists and reads orders as before: it sends no contact, and a save that sends no header keeps the stored one.)
--
-- The person to talk to at a customer.
--
-- The contacts. customer_contacts holds the persons a business knows at one of its billing customers: a name, a
-- function, an e-mail, a phone, a note, and at most one preferred contact per customer. A contact is personal data: it
-- joins the business's export, it is read by whoever reads the billing customers, and it is written only through its
-- commands, by whoever manages them, while sales orders are on (only an order names a contact). A contact is retired
-- (kept, still named by the orders that name it, no longer offered) or erased (its row deleted, at the person's request
-- or when it was a mistake). Each change at the revision the editor read, so two editors never overwrite each other.
--
-- The order's contact. An order names one person as the header key `contact`, a copy {contact_id, name, email, phone}:
-- naming one of the customer's contacts copies that contact as it stands at the save; a contact of another customer is
-- refused; a person typed without an id is kept as typed. The confirmation freezes the copy with the header and an
-- amendment copies it, so a contact edited, retired or erased later moves no confirmed order.
--
-- The suggestions. order_contact_suggestions_v1 answers the persons an order of a customer may name: the customer's
-- contacts that are not retired, the preferred one first; then, only when the customer is linked to another business
-- by a confirmed link, the persons that business's published card shows (public_workspace_cards, which anyone may read
-- already), with the name the card publishes and nothing else. The linked business's member list is never read.
--
-- Refusals, all of existing codes: DKQ06 with the field for a contact that is not as it should be (name, function,
-- email, phone, note, preferred, contact_id, subject_id) and for an order's contact (contact, contact_id); DKQ02 for a
-- contact changed since it was read; DKU04 for a subject that is no customer of the business; DKQ10 when sales orders
-- are off; DKN01, DKU02 for whoever may not, as the other commands of the billing customers.

-- ── the contacts of a customer ──────────────────────────────────────────────────────────────────────────────────────
create table public.customer_contacts (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  function text not null default '' check (char_length(function) <= 60),
  email text not null default '' check (char_length(email) <= 254),
  phone text not null default '' check (char_length(phone) <= 40),
  note text not null default '' check (char_length(note) <= 200),
  preferred boolean not null default false,
  retired_at timestamptz,
  revision integer not null default 1 check (revision >= 1),
  -- a retired contact is offered for nothing new, so it is never the one offered first
  check (not preferred or retired_at is null),
  -- the customer is a subject of the same business; its contacts go with it
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('customer_contacts');
-- read as the billing customers are; written only through the commands below
select public.ensure_table_guards('public.customer_contacts',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
create unique index customer_contacts_one_preferred on public.customer_contacts (member_id) where preferred;
create index customer_contacts_customer on public.customer_contacts (workspace_id, member_id);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_contacts', null);
-- END EXPORT TABLE ROWS

-- The contact [c] as its commands and its list answer it.
create or replace function public.customer_contact_json(c public.customer_contacts)
returns jsonb
language sql immutable set search_path = public as $fn$
  select jsonb_build_object('id', c.id, 'subject_id', c.member_id, 'name', c.name, 'function', c.function,
                            'email', c.email, 'phone', c.phone, 'note', c.note, 'preferred', c.preferred,
                            'retired', c.retired_at is not null, 'revision', c.revision);
$fn$;
revoke execute on function public.customer_contact_json(public.customer_contacts) from public, anon, authenticated;

-- Who may change the contacts of the customers of [p_workspace_id]: whoever manages the billing customers, in the app
-- (billing_manage_guard: DKN01, DKU02), while sales orders are on (DKQ10: only an order names a contact).
create or replace function public.customer_contacts_write_guard(p_workspace_id uuid)
returns void
language plpgsql stable set search_path = public as $fn$
begin
  perform public.billing_manage_guard(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
end;
$fn$;
revoke execute on function public.customer_contacts_write_guard(uuid) from public, anon, authenticated;

-- Every contact of the customer [p_subject] of [p_workspace_id], retired ones included (said so): the ones in use
-- first, the preferred one first among them, then by name. Read by whoever reads the billing customers (DKN01) while
-- sales orders are on (DKQ10).
create or replace function public.customer_contacts_v1(p_workspace_id uuid, p_subject uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  return coalesce((
    select jsonb_agg(public.customer_contact_json(c)
                     order by c.retired_at is not null, not c.preferred, lower(c.name), c.id)
      from public.customer_contacts c
     where c.workspace_id = p_workspace_id and c.member_id = p_subject), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.customer_contacts_v1(uuid, uuid) from public, anon;
grant execute on function public.customer_contacts_v1(uuid, uuid) to authenticated;

-- Saves the contact [p_contact] of a customer of [p_workspace_id] under the request [p_request_id]: a new one names its
-- `subject_id`; a change names its `id` and, when it gives its `revision`, is refused (DKQ02) unless that is the
-- revision stored. A field not sent keeps its value. Making a contact preferred frees the customer's other preferred
-- one. Answers the contact as saved; the same request sent again answers it again and writes nothing.
create or replace function public.customer_contact_save_v1(p_workspace_id uuid, p_request_id uuid, p_contact jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_digest text;
  v_done jsonb;
  v_row public.customer_contacts;
  v_subject uuid;
  v_name text;
  v_function text;
  v_email text;
  v_phone text;
  v_note text;
  v_preferred boolean;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  if p_contact is null or jsonb_typeof(p_contact) <> 'object' then
    raise exception 'a contact is an object of named fields' using errcode = 'DKQ06', detail = 'contact';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_contact::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_contact ->> 'id', '') is not null then
    if (p_contact ->> 'id') !~ v_uuid then
      raise exception 'a contact is named by its identity' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    select * into v_row from public.customer_contacts
     where id = (p_contact ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    if p_contact ? 'revision' and (p_contact ->> 'revision') is distinct from v_row.revision::text then
      raise exception 'the contact changed since it was read' using errcode = 'DKQ02';
    end if;
    v_subject := v_row.member_id;
  else
    if coalesce(p_contact ->> 'subject_id', '') !~ v_uuid then
      raise exception 'a contact names its customer' using errcode = 'DKQ06', detail = 'subject_id';
    end if;
    v_subject := (p_contact ->> 'subject_id')::uuid;
    if not public.billing_customer_ok(p_workspace_id, v_subject) then
      raise exception 'unknown billing subject' using errcode = 'DKU04';
    end if;
  end if;
  -- a field sent is the new value, a field not sent keeps the stored one (or its default, for a new contact)
  v_name := case when p_contact ? 'name' then btrim(coalesce(p_contact ->> 'name', '')) else coalesce(v_row.name, '') end;
  v_function := case when p_contact ? 'function' then btrim(coalesce(p_contact ->> 'function', ''))
                     else coalesce(v_row.function, '') end;
  v_email := case when p_contact ? 'email' then btrim(coalesce(p_contact ->> 'email', '')) else coalesce(v_row.email, '') end;
  v_phone := case when p_contact ? 'phone' then btrim(coalesce(p_contact ->> 'phone', '')) else coalesce(v_row.phone, '') end;
  v_note := case when p_contact ? 'note' then btrim(coalesce(p_contact ->> 'note', '')) else coalesce(v_row.note, '') end;
  v_preferred := case when p_contact ? 'preferred' then coalesce((p_contact ->> 'preferred') = 'true', false)
                      else coalesce(v_row.preferred, false) end;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a contact has a name of 1 to 120 characters' using errcode = 'DKQ06', detail = 'name';
  end if;
  if char_length(v_function) > 60 then
    raise exception 'a function is at most 60 characters' using errcode = 'DKQ06', detail = 'function';
  end if;
  -- the address form the supplier contacts and the e-mails of the business take
  if v_email <> '' and (char_length(v_email) > 254
                        or v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$') then
    raise exception 'the e-mail of a contact is an address' using errcode = 'DKQ06', detail = 'email';
  end if;
  if char_length(v_phone) > 40 then
    raise exception 'a phone is at most 40 characters' using errcode = 'DKQ06', detail = 'phone';
  end if;
  if char_length(v_note) > 200 then
    raise exception 'a note is at most 200 characters' using errcode = 'DKQ06', detail = 'note';
  end if;
  if v_preferred and v_row.retired_at is not null then
    raise exception 'a retired contact is not the preferred one' using errcode = 'DKQ06', detail = 'preferred';
  end if;
  -- one preferred contact per customer: making this one preferred frees the other, whose revision moves too
  if v_preferred then
    update public.customer_contacts set preferred = false, revision = revision + 1
     where member_id = v_subject and preferred and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.customer_contacts (workspace_id, member_id, name, function, email, phone, note, preferred)
    values (p_workspace_id, v_subject, v_name, v_function, v_email, v_phone, v_note, v_preferred)
    returning * into v_row;
  else
    update public.customer_contacts
       set name = v_name, function = v_function, email = v_email, phone = v_phone, note = v_note,
           preferred = v_preferred, revision = revision + 1
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_save', v_digest,
                               public.customer_contact_json(v_row));
end;
$fn$;
revoke execute on function public.customer_contact_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.customer_contact_save_v1(uuid, uuid, jsonb) to authenticated;

-- Retires the contact [p_id] of [p_workspace_id] ([p_retired] true or null), or brings it back (false), under the request
-- [p_request_id]. A retired contact is no longer the preferred one, and bringing it back does not make it so again. The
-- orders that name it keep naming it. Answers the contact; an unknown one is refused (DKQ06 `contact_id`).
create or replace function public.customer_contact_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid,
  p_retired boolean)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.customer_contacts;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.customer_contacts where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
  end if;
  update public.customer_contacts
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end,
         preferred = case when coalesce(p_retired, true) then false else preferred end,
         revision = revision + 1
   where id = v_row.id returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_retire', v_digest,
                               public.customer_contact_json(v_row));
end;
$fn$;
revoke execute on function public.customer_contact_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.customer_contact_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- Erases the contact [p_id] of [p_workspace_id] under the request [p_request_id]: its row is deleted, so its name, its
-- e-mail and its phone are gone from the business's contacts and from its export. An order that named it keeps its
-- own copy, as an invoice keeps the name it was addressed to: the order is the business's record of what was agreed.
-- Answers the id erased; an unknown one is refused (DKQ06 `contact_id`).
create or replace function public.customer_contact_erase_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_id uuid;
begin
  perform public.customer_contacts_write_guard(p_workspace_id);
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  delete from public.customer_contacts where id = p_id and workspace_id = p_workspace_id returning id into v_id;
  if v_id is null then
    raise exception 'unknown contact' using errcode = 'DKQ06', detail = 'contact_id';
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest,
                               jsonb_build_object('id', v_id, 'erased', true));
end;
$fn$;
revoke execute on function public.customer_contact_erase_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.customer_contact_erase_v1(uuid, uuid, uuid) to authenticated;

-- The persons an order of the customer [p_subject] of [p_workspace_id] may name as its contact, in the order offered:
-- the customer's contacts that are not retired, the preferred one first, then by name, each with what an order copies
-- of it and how it is known (source `contact`); then, for each business the customer is linked to by a confirmed link,
-- the persons that business's published card shows, in the card's order, with the name the card publishes and nothing
-- else (source `card`). The card is the public one anybody reads; a business without a published card adds nobody.
-- Asked by the issuer of the business, in the app, while sales orders are on (customer_order_actor), for a customer of
-- the business (DKI01, as the order's save).
create or replace function public.order_contact_suggestions_v1(p_workspace_id uuid, p_subject uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.customer_order_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  return coalesce((
    select jsonb_agg(s.e order by s.k1, s.k2, s.k3)
      from (select 0 as k1, case when c.preferred then 0 else 1 end as k2, lower(c.name) || c.id::text as k3,
                   jsonb_build_object('source', 'contact', 'contact_id', c.id, 'name', c.name, 'function', c.function,
                                      'email', c.email, 'phone', c.phone, 'preferred', c.preferred) as e
              from public.customer_contacts c
             where c.workspace_id = p_workspace_id and c.member_id = p_subject and c.retired_at is null
            union all
            -- only the name: the card also says who owns the business and who may be reached now, which is not the
            -- person's to an order
            select 1, 0, l.target_workspace_id::text || lpad(x.pos::text, 6, '0'),
                   jsonb_build_object('source', 'card', 'name', btrim(x.person ->> 'name'))
              from public.billing_party_links l
              join public.public_workspace_cards w on w.workspace_id = l.target_workspace_id
             cross join lateral jsonb_array_elements(case when jsonb_typeof(w.document -> 'contacts') = 'array'
                                                          then w.document -> 'contacts' else '[]'::jsonb end)
                        with ordinality x(person, pos)
             where l.workspace_id = p_workspace_id and l.member_id = p_subject and l.state = 'confirmed'
               and jsonb_typeof(x.person) = 'object' and coalesce(btrim(x.person ->> 'name'), '') <> '') s),
    '[]'::jsonb);
end;
$fn$;
revoke execute on function public.order_contact_suggestions_v1(uuid, uuid) from public, anon;
grant execute on function public.order_contact_suggestions_v1(uuid, uuid) to authenticated;

-- ── the order's contact ─────────────────────────────────────────────────────────────────────────────────────────────
-- The header [p_header] of an order of [p_workspace_id], cleaned: '{}' for none; refused (DKQ06) when it is no object,
-- names a key no step defined or gives a key of the wrong shape. The three keys of the order's kind (order_type,
-- returns_order_id, project_id) are checked here and returned out of the header: they are columns of the order, which
-- customer_order_type_set writes, so the revision's header never holds a second copy of them. The currency is a code
-- of the currency reference, written as the reference writes it (DKQ06 `currency`); whether the order may be in it is
-- decided by customer_order_currency_set, which knows the order. The method is a word of the governed list (DKQ06
-- `payment_method`). The contact is an object of a name and, when given, an e-mail, a phone and the id of the contact
-- it copies (DKQ06 `contact`); whether that id is one of the customer's is decided by customer_order_contact_set, which
-- knows the customer. A key sent as JSON null is let through: the save reads it as the removal of that key (for a kind
-- key: its default; for the currency: the order's; for the method and the contact: none).
-- restates 1248
create or replace function public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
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
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency'
                                                 - 'payment_method' - 'contact') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header - 'order_type' - 'returns_order_id' - 'project_id';
end;
$fn$;
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

-- The cleaned header [p_header] of an order of the customer [p_subject] of [p_workspace_id], with its contact made the
-- copy the order keeps: one of the customer's contacts, named by its id, copied as it stands now (its name, e-mail and
-- phone; what else was sent is not taken); a person typed without an id, kept as typed, trimmed. A contact of another
-- customer is refused (DKQ06 `contact_id`). An id the business no longer holds (a contact erased since the editor read
-- it) is kept as typed, without its id: the person is still the one to talk to, and nothing of anyone else is read. A
-- header without a contact, or with the contact sent as null, is answered as it came.
create or replace function public.customer_order_contact_set(p_workspace_id uuid, p_subject uuid, p_header jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_sent jsonb := p_header -> 'contact';
  v_row public.customer_contacts;
begin
  if coalesce(v_sent, 'null'::jsonb) = 'null'::jsonb then
    return p_header;
  end if;
  if nullif(v_sent ->> 'contact_id', '') is not null then
    select * into v_row from public.customer_contacts
     where id = (v_sent ->> 'contact_id')::uuid and workspace_id = p_workspace_id;
    if v_row.id is not null and v_row.member_id <> p_subject then
      raise exception 'the contact of an order is one of its customer''s' using errcode = 'DKQ06', detail = 'contact_id';
    end if;
    if v_row.id is not null then
      return p_header || jsonb_build_object('contact', jsonb_build_object('contact_id', v_row.id, 'name', v_row.name,
                                                                          'email', v_row.email, 'phone', v_row.phone));
    end if;
  end if;
  return p_header || jsonb_build_object('contact', jsonb_build_object('contact_id', null,
    'name', btrim(v_sent ->> 'name'), 'email', btrim(coalesce(v_sent ->> 'email', '')),
    'phone', btrim(coalesce(v_sent ->> 'phone', ''))));
end;
$fn$;
revoke execute on function public.customer_order_contact_set(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── the anchored change: the order's save makes the contact's copy ──────────────────────────────────────────────────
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
  -- the contact a save names is checked against the order's customer and copied as it stands, before anything is written
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)'::regprocedure),
    $o$  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
$o$,
    $n$  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order's contact is one of its customer's, copied as it stands, or a person typed
  v_header := public.customer_order_contact_set(p_workspace_id, p_subject, v_header);
$n$);
  if v_def is null then raise exception '1249: save_customer_order_draft_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1249);
