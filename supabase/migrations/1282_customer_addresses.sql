-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; three new functions the app calls and five internal ones; billing_party_clean restated with the same
--  answers; the two erasures also remove the new rows. An app of the last release reads and writes customers as before.)
--
-- A business keeps other addresses of a billing customer beside the one it is billed at.
--   * customer_addresses: a label of 1 to 80 characters, a recipient, the postal address, a phone and a note. One of a
--     customer's addresses at most is its default for a delivery. An address is archived, never deleted. It is personal
--     data: nobody reads the table directly, only through the functions below, and it leaves with the person and with the
--     customer.
--   * postal_address_clean(address): the postal fields of an address as trimmed text. billing_party_clean takes its
--     postal fields from it, so a customer and its other addresses are read by one rule. The country (normalised, of the
--     postal list: DKX08) and the lengths are held by the same triggers and checks as those of billing_parties.
--   * customer_addresses_v1 lists a customer's addresses; save_customer_address_v1 makes or edits one;
--     archive_customer_address_v1 archives one or takes it back.
--   * An address made the default frees the one before, whose revision moves too. An archived default leaves none.
-- Who may: writing, whoever manages the billing customers, in the app (billing_manage_guard: DKN01, DKU02); reading,
-- whoever reads the billing customers (DKN01). Part of the billing customers: no feature and no right of its own.
-- Refusals: DKU04 no such billing customer (a member is answered as an unknown one); DKU05 the address changed since it
-- was read; DKU14 a field that is missing, too long or of a wrong shape (detail: the field; street when the address has
-- neither street, postal code nor city; address when it is no object); DKU15 no such address of the customer; DKU16 an
-- archived address is made no default. A country or a postal field is refused as for the customer (DKX08, 23514).

-- ── the table ───────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  label text not null check (label = btrim(label) and char_length(label) between 1 and 80),
  recipient text not null default '' check (char_length(recipient) <= 200),
  -- the lengths and the country of billing_parties
  street text not null default '' check (char_length(street) <= 200),
  postal_code text not null default '' check (char_length(postal_code) <= 40),
  city text not null default '' check (char_length(city) <= 120),
  subdivision text not null default '' check (char_length(subdivision) <= 120),
  country_code text not null default '' check (public.country_code_ok(country_code, true)),
  phone text not null default '' check (char_length(phone) <= 60),
  note text not null default '' check (char_length(note) <= 200),
  default_for_delivery boolean not null default false,
  archived_at timestamptz,
  revision integer not null default 1 check (revision >= 1),
  -- an archived address is offered for nothing new, so it is never the one taken first
  check (not default_for_delivery or archived_at is null),
  -- the customer is a subject of the same business; its addresses go with it
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('customer_addresses');
select public.ensure_table_guards('public.customer_addresses',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
-- read through customer_addresses_v1 alone: a direct read gives no row to anybody
drop policy customer_addresses_select on public.customer_addresses;
create unique index customer_addresses_one_default on public.customer_addresses (member_id) where default_for_delivery;
create index customer_addresses_customer on public.customer_addresses (workspace_id, member_id);
create trigger country_code_normalised before insert or update on public.customer_addresses
  for each row execute function public.country_code_normalised('country_code');
create trigger master_references_known before insert or update of country_code on public.customer_addresses
  for each row execute function public.master_references_known('country_code', 'postal_country?');
comment on table public.customer_addresses is
  'The addresses a business keeps for a billing customer beside the one it is billed at. Personal data, read and written '
  'only by its functions.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_addresses', null);
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('customer_addresses', 'customer_addresses', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- ── one reading of a postal address ─────────────────────────────────────────────────────────────────────────────────
-- The postal fields of [p_address] that are text, trimmed; any other key and any other value is left out. Never null.
create or replace function public.postal_address_clean(p_address jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select coalesce(jsonb_object_agg(k, btrim(p_address ->> k)), '{}'::jsonb)
    from unnest(array['street', 'postal_code', 'city', 'subdivision', 'country_code']) k
   where p_address ? k and jsonb_typeof(p_address -> k) = 'string';
$fn$;
revoke execute on function public.postal_address_clean(jsonb) from public, anon, authenticated;

-- restates 0821
create or replace function public.billing_party_clean(p_party jsonb) returns jsonb
language sql immutable as $fn$
  -- Only the named fields, as trimmed text; anything else is ignored. The postal ones are an address's.
  select coalesce(jsonb_object_agg(k, btrim(p_party ->> k)), '{}'::jsonb) || public.postal_address_clean(p_party)
    from unnest(array['courtesy','first_name','last_name','company','vat_id','legal_id','email','phone']) k
   where p_party ? k and jsonb_typeof(p_party -> k) = 'string';
$fn$;
revoke execute on function public.billing_party_clean(jsonb) from public, anon, authenticated;

-- ── reading ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The address [a] as its commands and its list answer it.
create or replace function public.customer_address_json(a public.customer_addresses)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object(
    'id', a.id, 'subject_id', a.member_id, 'label', a.label, 'recipient', a.recipient, 'street', a.street,
    'postal_code', a.postal_code, 'city', a.city, 'subdivision', a.subdivision, 'country_code', a.country_code,
    'phone', a.phone, 'note', a.note, 'default_for_delivery', a.default_for_delivery,
    'archived', a.archived_at is not null, 'revision', a.revision);
$fn$;
revoke execute on function public.customer_address_json(public.customer_addresses) from public, anon, authenticated;

-- Every address of the billing customer [p_subject] of [p_workspace_id], archived ones included (said so) and last, the
-- default first, then by label. Read by whoever reads the billing customers (DKN01).
create or replace function public.customer_addresses_v1(p_workspace_id uuid, p_subject uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  if not exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace_id and m.status = 'customer') then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  return coalesce((
    select jsonb_agg(public.customer_address_json(a)
                     order by a.archived_at is not null, not a.default_for_delivery, lower(a.label), a.id)
      from public.customer_addresses a
     where a.workspace_id = p_workspace_id and a.member_id = p_subject), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.customer_addresses_v1(uuid, uuid) from public, anon;
grant execute on function public.customer_addresses_v1(uuid, uuid) to authenticated;

-- ── writing ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Refuses the fields of [a] that are its own (DKU14, the field as detail); its country and the lengths of its postal
-- fields are held by the table, as those of the customer.
create or replace function public.customer_address_check(a public.customer_addresses)
returns void language plpgsql immutable set search_path = public as $fn$
begin
  if char_length(a.label) not between 1 and 80 then
    raise exception 'an address has a label of 1 to 80 characters' using errcode = 'DKU14', detail = 'label';
  end if;
  if a.street = '' and a.postal_code = '' and a.city = '' then
    raise exception 'an address has a street, a postal code or a city' using errcode = 'DKU14', detail = 'street';
  end if;
  if char_length(a.recipient) > 200 then
    raise exception 'a recipient is at most 200 characters' using errcode = 'DKU14', detail = 'recipient';
  end if;
  if char_length(a.phone) > 60 then
    raise exception 'a phone is at most 60 characters' using errcode = 'DKU14', detail = 'phone';
  end if;
  if char_length(a.note) > 200 then
    raise exception 'a note is at most 200 characters' using errcode = 'DKU14', detail = 'note';
  end if;
  if a.default_for_delivery and a.archived_at is not null then
    raise exception 'an archived address is not the default' using errcode = 'DKU16';
  end if;
end;
$fn$;
revoke execute on function public.customer_address_check(public.customer_addresses) from public, anon, authenticated;

-- Makes an address of the billing customer [p_subject] of [p_workspace_id], or edits the one [p_address] names by id at
-- the revision it was read. A field sent is the new value, one not sent keeps the stored one (or is empty). Made the
-- default for a delivery, it frees the one before. Once per [p_request_id]: the same request again gives the first answer.
create or replace function public.save_customer_address_v1(
  p_workspace_id uuid, p_request_id uuid, p_subject uuid, p_address jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_id text;
  v_subject uuid;
  v_in jsonb;
  v_digest text;
  v_done jsonb;
  v_row public.customer_addresses;
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_address is null or jsonb_typeof(p_address) <> 'object' then
    raise exception 'an address is an object of named fields' using errcode = 'DKU14', detail = 'address';
  end if;
  v_digest := md5(concat_ws('|', p_workspace_id, coalesce(p_subject::text, ''), p_address));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_address_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the customer is held until the end, so two saves of its addresses follow each other and the later default wins
  select m.id into v_subject from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace_id and m.status = 'customer'
   for update;
  if v_subject is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  v_id := nullif(p_address ->> 'id', '');
  if v_id is not null then
    -- a text that is no id names no address of the customer
    if v_id ~ v_uuid then
      select * into v_row from public.customer_addresses a
       where a.id = v_id::uuid and a.workspace_id = p_workspace_id and a.member_id = v_subject
       for update;
    end if;
    if v_row.id is null then raise exception 'unknown address' using errcode = 'DKU15'; end if;
    if v_row.revision::text is distinct from (p_address ->> 'revision') then
      raise exception 'the address changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
    end if;
  end if;
  if p_address ? 'default_for_delivery' and jsonb_typeof(p_address -> 'default_for_delivery') <> 'boolean' then
    raise exception 'an address is the default or it is not' using errcode = 'DKU14', detail = 'default_for_delivery';
  end if;
  v_in := public.postal_address_clean(p_address) || coalesce((
    select jsonb_object_agg(k, btrim(p_address ->> k)) from unnest(array['label', 'recipient', 'phone', 'note']) k
     where jsonb_typeof(p_address -> k) = 'string'), '{}'::jsonb);
  v_row.label := coalesce(v_in ->> 'label', v_row.label, '');
  v_row.recipient := coalesce(v_in ->> 'recipient', v_row.recipient, '');
  v_row.street := coalesce(v_in ->> 'street', v_row.street, '');
  v_row.postal_code := coalesce(v_in ->> 'postal_code', v_row.postal_code, '');
  v_row.city := coalesce(v_in ->> 'city', v_row.city, '');
  v_row.subdivision := coalesce(v_in ->> 'subdivision', v_row.subdivision, '');
  v_row.country_code := coalesce(v_in ->> 'country_code', v_row.country_code, '');
  v_row.phone := coalesce(v_in ->> 'phone', v_row.phone, '');
  v_row.note := coalesce(v_in ->> 'note', v_row.note, '');
  v_row.default_for_delivery := coalesce((p_address ->> 'default_for_delivery')::boolean, v_row.default_for_delivery, false);
  perform public.customer_address_check(v_row);
  if v_row.default_for_delivery then
    update public.customer_addresses set default_for_delivery = false, revision = revision + 1
     where member_id = v_subject and default_for_delivery and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.customer_addresses (workspace_id, member_id, label, recipient, street, postal_code, city,
                                           subdivision, country_code, phone, note, default_for_delivery)
    values (p_workspace_id, v_subject, v_row.label, v_row.recipient, v_row.street, v_row.postal_code, v_row.city,
            v_row.subdivision, v_row.country_code, v_row.phone, v_row.note, v_row.default_for_delivery)
    returning * into v_row;
  else
    update public.customer_addresses
       set label = v_row.label, recipient = v_row.recipient, street = v_row.street, postal_code = v_row.postal_code,
           city = v_row.city, subdivision = v_row.subdivision, country_code = v_row.country_code, phone = v_row.phone,
           note = v_row.note, default_for_delivery = v_row.default_for_delivery, revision = revision + 1
     where id = v_row.id
    returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_address_save', v_digest,
                               public.customer_address_json(v_row));
end;
$fn$;
revoke execute on function public.save_customer_address_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_customer_address_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- Archives the address [p_id] of a billing customer of [p_workspace_id] ([p_archived] true) or takes it back (false), at
-- the revision it was read. An archived default leaves its customer without one, and is not the default again when it is
-- taken back. Once per [p_request_id].
create or replace function public.archive_customer_address_v1(
  p_workspace_id uuid, p_request_id uuid, p_id uuid, p_archived boolean, p_expected_revision integer)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.customer_addresses;
begin
  perform public.billing_manage_guard(p_workspace_id);
  v_digest := md5(concat_ws('|', p_workspace_id, coalesce(p_id::text, ''), coalesce(p_archived, true),
                            coalesce(p_expected_revision::text, '')));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_address_archive', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the customer first, as a save does, so the two never wait for each other
  perform 1 from public.members m
    join public.customer_addresses a on a.workspace_id = m.workspace_id and a.member_id = m.id
   where a.id = p_id and a.workspace_id = p_workspace_id and m.status = 'customer'
   for update of m;
  if not found then raise exception 'unknown address' using errcode = 'DKU15'; end if;
  select * into v_row from public.customer_addresses a
   where a.id = p_id and a.workspace_id = p_workspace_id
   for update;
  if v_row.id is null then raise exception 'unknown address' using errcode = 'DKU15'; end if;
  if v_row.revision is distinct from p_expected_revision then
    raise exception 'the address changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
  end if;
  update public.customer_addresses
     set archived_at = case when coalesce(p_archived, true) then coalesce(archived_at, now()) end,
         default_for_delivery = default_for_delivery and not coalesce(p_archived, true),
         revision = revision + 1
   where id = v_row.id
  returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_address_archive', v_digest,
                               public.customer_address_json(v_row));
end;
$fn$;
revoke execute on function public.archive_customer_address_v1(uuid, uuid, uuid, boolean, integer) from public, anon;
grant execute on function public.archive_customer_address_v1(uuid, uuid, uuid, boolean, integer) to authenticated;

-- ── the erasures ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Forgets the stored answers of the operations [p_operations] of [p_workspace_id] that are about [p_subject] (their key
-- subject_id): an answer kept for a retry repeats personal data, so it goes when that data is erased.
create or replace function public.request_answers_erase(p_workspace_id uuid, p_operations text[], p_subject uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  delete from public.purchase_requests
   where workspace_id = p_workspace_id and operation = any (p_operations) and result ->> 'subject_id' = p_subject::text;
end;
$fn$;
revoke execute on function public.request_answers_erase(uuid, text[], uuid) from public, anon, authenticated;

-- Removes the addresses of the subject [p_member] of [p_workspace_id], and the stored answers of the commands that wrote
-- them.
create or replace function public.customer_addresses_erase(p_workspace_id uuid, p_member uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  delete from public.customer_addresses where workspace_id = p_workspace_id and member_id = p_member;
  perform public.request_answers_erase(p_workspace_id, array['customer_address_save', 'customer_address_archive'], p_member);
end;
$fn$;
revoke execute on function public.customer_addresses_erase(uuid, uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- erase_my_membership: the addresses of a person who was a customer go with their notes
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.erase_my_membership(uuid)'::regprocedure),
    $o$  delete from public.member_notes where from_member_id = v_me.id;$o$,
    $n$  delete from public.member_notes where from_member_id = v_me.id;
  perform public.customer_addresses_erase(p_workspace_id, v_me.id);$n$);
  if v_def is null then
    raise exception '1282: erase_my_membership anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- one_time_customer_release: an address is the customer's own, as its party is: it keeps no customer and goes with it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_temp.anchor_replace(
      pg_get_functiondef('public.one_time_customer_release(uuid, uuid)'::regprocedure),
      $o$       -- the party is the customer's own and goes with it
       and c.conrelid <> 'public.billing_parties'::regclass$o$,
      $n$       -- the party and the addresses are the customer's own and go with it
       and c.conrelid not in ('public.billing_parties'::regclass, 'public.customer_addresses'::regclass)$n$),
    $o$  delete from public.billing_parties where member_id = p_member;$o$,
    $n$  perform public.customer_addresses_erase(p_workspace, p_member);
  delete from public.billing_parties where member_id = p_member;$n$);
  if v_def is null then
    raise exception '1282: one_time_customer_release anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1282);
