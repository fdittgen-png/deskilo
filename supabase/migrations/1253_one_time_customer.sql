-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column of members, `one_time`; two new parameters with defaults on save_customer_order_draft_v1
--  (p_one_time_party, p_request_id) and one on billing_customers_v1 (p_include_one_time); one key, `one_time`, on each
--  row of billing_customers_v1; one new command, keep_one_time_customer_v1. An app of the last release saves, lists and
--  discards orders and lists the customers as before: it sends neither new parameter, it has made no one-time customer,
--  so its list is the list it read before.)
--
-- An order for someone met once.
--
-- A one-time customer is a real billing customer: a members row of status `customer` with its billing party, made by
-- the order and marked `one_time`. Everything that reads a customer (the invoice, the statement, the VAT, the
-- e-invoice) reads it unchanged. The mark only keeps it out of the way: billing_customers_v1 leaves it out unless asked
-- (p_include_one_time), so no picker offers it, and a second order naming it is refused. The seller keeps it as a regular
-- customer with keep_one_time_customer_v1, and from then on it is one like any other.
--
-- The order makes it. save_customer_order_draft_v1 takes, in place of a customer, the party a one-time customer is
-- billed under (p_one_time_party) and the request id of the save (p_request_id). The first save makes the customer
-- through billing_customer_create_once with that request id, so a save retried after a lost answer finds the same
-- customer, and the order already made for it. Until the order's first confirmation a later save of the draft edits that
-- party in place (billing_party_save_v1); from the first confirmation on the party is no longer the order's to change,
-- and the customer's ordinary rules apply. The party needs a name or a company, as every billing customer does
-- (DKU03); billing_party_clean is used as it is.
--
-- Discarding the draft of an order that was never confirmed removes its one-time customer, unless something else now
-- refers to it (an invoice, a payment, a contact, another record of any kind). An order that was confirmed keeps it.
--
-- Rights and refusals, all of existing codes: making or editing a one-time customer is making or editing a billing
-- customer, so it needs the right to manage them besides the issuer's (billing_manage_guard: DKN01, DKU02). With
-- oneTimeCustomers off the party is refused (DKQ10). A party that is no object, or sent beside a customer, is refused
-- (DKQ06 `one_time_party`); a party sent once the order was confirmed, or for an order whose customer is not one-time,
-- and a new order naming a one-time customer, are refused (DKQ03 `one_time_customer`). A save that makes a customer
-- needs its request id (DKG11); the same id with another party is refused (DKG30).

-- ── the feature ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('oneTimeCustomers', 'salesOrders', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── the mark ────────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a customer's row reads that the order made it for one sale)
alter table public.members add column if not exists one_time boolean not null default false;
comment on column public.members.one_time is
  'A billing customer made by an order for someone met once: left out of the customer list and refused by a second '
  'order until the seller keeps it (keep_one_time_customer_v1). False for every other member.';

-- A member who returns to the business has joined it, so is no one-time customer: the mark is reset with the rights,
-- the plan and the terms of the membership before.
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
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.house_member_return_columns()'::regprocedure),
    $o$"vat_treatment", "vat_exemption_reason", "payment_term_profile_id"]$o$,
    $n$"vat_treatment", "vat_exemption_reason", "payment_term_profile_id", "one_time"]$n$);
  if v_def is null then
    raise exception '1253: house_member_return_columns anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the customer list ───────────────────────────────────────────────────────────────────────────────────────────────
-- The billing customers of [p_workspace], each with its status, capacity, usual payment method, whether it is archived
-- and whether it is a one-time customer. A one-time customer is left out unless [p_include_one_time] asks for it, so a
-- caller that does not send it reads the list it read before. Refused (DKN01) to whoever may not read the customers.
-- Restated whole: a new parameter is a new signature.
-- restates 1102
drop function if exists public.billing_customers_v1(uuid);
create or replace function public.billing_customers_v1(p_workspace uuid, p_include_one_time boolean default false)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.billing_party_json(b)
                     || jsonb_build_object('status', m.status, 'capacity', m.customer_capacity,
                                           'customer_only', m.status = 'customer',
                                           'payment_method', m.default_payment_method,
                                           'archived', b.archived_at is not null,
                                           'one_time', m.one_time)
                     order by lower(b.company), lower(b.last_name), b.member_id)
      from public.billing_parties b join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace
       -- a customer met once is not one to choose again until the seller keeps it
       and (coalesce(p_include_one_time, false) or not m.one_time)), '[]'::jsonb);
end
$fn$;
revoke execute on function public.billing_customers_v1(uuid, boolean) from public, anon;
grant execute on function public.billing_customers_v1(uuid, boolean) to authenticated;

-- ── keeping one ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- Makes the one-time customer [p_member_id] of [p_workspace] a regular one: listed, offered by the pickers and named by
-- any later order. Keeping a customer that is already regular answers the same. Refused as the other commands of the
-- billing customers: a signed-out caller, an assistant (DKU02) or a member without the right to manage the customers
-- (DKN01); a subject that is no billing customer of the business (DKU04). It needs no feature: a one-time customer made
-- while the feature was on can be kept after it was switched off.
create or replace function public.keep_one_time_customer_v1(p_workspace uuid, p_member_id uuid)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
begin
  perform public.billing_manage_guard(p_workspace);
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace and status = 'customer'
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  update public.members set one_time = false where id = v_member.id and one_time;
  return jsonb_build_object('subject_id', v_member.id, 'one_time', false);
end;
$fn$;
revoke execute on function public.keep_one_time_customer_v1(uuid, uuid) from public, anon;
grant execute on function public.keep_one_time_customer_v1(uuid, uuid) to authenticated;

-- Removes the one-time customer [p_member] of [p_workspace] when nothing refers to it any more; true when it was
-- removed. Its billing party goes with it. Every foreign key that names a member is read from the catalogue, so a table
-- added later is asked too: an invoice, a payment, a contact or any other record keeps the customer. A regular customer
-- is never removed here.
create or replace function public.one_time_customer_release(p_workspace uuid, p_member uuid)
returns boolean
language plpgsql security definer set search_path = public as $fn$
declare
  v_ref record;
  v_used boolean;
begin
  if not exists (select 1 from public.members m
                  where m.id = p_member and m.workspace_id = p_workspace and m.status = 'customer' and m.one_time) then
    return false;
  end if;
  for v_ref in
    select c.conrelid::regclass as tbl, a.attname as col
      from pg_constraint c
     cross join lateral unnest(c.conkey, c.confkey) k(own, ref)
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.own
      join pg_attribute r on r.attrelid = c.confrelid and r.attnum = k.ref
     where c.contype = 'f' and c.confrelid = 'public.members'::regclass and r.attname = 'id'
       -- the party is the customer's own and goes with it
       and c.conrelid <> 'public.billing_parties'::regclass
  loop
    execute format('select exists (select 1 from %s where %I = $1)', v_ref.tbl, v_ref.col) into v_used using p_member;
    if v_used then return false; end if;
  end loop;
  delete from public.billing_parties where member_id = p_member;
  delete from public.members where id = p_member;
  return true;
end;
$fn$;
revoke execute on function public.one_time_customer_release(uuid, uuid) from public, anon, authenticated;

-- ── the order's save ────────────────────────────────────────────────────────────────────────────────────────────────
-- Creates an order of the customer [p_subject] ([p_order_id] null) or edits the working draft of [p_order_id] at the
-- version [p_expected_version] the issuer read: its days, references, notes, lines and header. A new order takes the
-- header keys its customer gives (customer_order_header_defaults) that its first save does not name, a key named as
-- null included; a later save sending no header keeps the stored one, a header sent is merged key by key and a key
-- sent as null is removed. Every save states the draft's currency and the order's kind.
-- In place of a customer, a save may send [p_one_time_party], the party of a customer met once, with [p_request_id]:
-- the first save makes that customer, marked one-time, once per request id (a retry finds it and its order); a later
-- save of the draft of an order never confirmed edits its party. Answers the order, the revision and the version to
-- edit next. Refused: an unknown customer (DKI01), an unknown order (DKQ01), another customer, no open draft, a
-- one-time customer named by a new order or a party the order may no longer change (DKQ03), a stale draft (DKQ02), an
-- invalid field or header key, a line naming a currency, a party that is no object or sent beside a customer (DKQ06),
-- one-time customers switched off (DKQ10). Restated whole: its signature gains the two parameters.
-- restates 1248: 57 of 150 lines change
drop function if exists public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb);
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
                                  'replayed', true);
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
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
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
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end;
$fn$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb,
  jsonb, jsonb, uuid) from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb,
  jsonb, jsonb, uuid) to authenticated;

-- ── the discard ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- Discards the working draft of the order [p_order_id] of [p_workspace_id]. An order never confirmed goes with its
-- draft, and so does its one-time customer when nothing else refers to it (one_time_customer_release); a confirmed
-- order keeps its revision in force, and its customer. Refused: an unknown order (DKQ01), no draft (DKQ03).
-- restates 1115
create or replace function public.discard_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.status = 'draft' order by r.revision desc limit 1;
  if v_rev.id is null then raise exception 'there is no draft to discard' using errcode = 'DKQ03'; end if;
  delete from public.customer_order_revisions where id = v_rev.id;
  if v_o.status = 'draft' then
    delete from public.customer_orders where id = v_o.id;
    -- the customer the order made for one sale has nothing left to be the customer of. The order's own right is
    -- enough to let it go, without the right to manage customers: a one-time customer is made only by an order's
    -- save (which needs that right), no other order may name it, and the release removes it only while it is still
    -- one-time, in this business and named by nothing else, so what goes is what this draft made
    perform public.one_time_customer_release(p_workspace_id, v_o.subject_member_id);
  end if;
  return jsonb_build_object('order_id', v_o.id, 'discarded', true);
end
$fn$;
revoke execute on function public.discard_customer_order_draft_v1(uuid, uuid) from public, anon;
grant execute on function public.discard_customer_order_draft_v1(uuid, uuid) to authenticated;

-- ── the generated catalogues: a configuration file may carry the switch, the money level names it ──────────────────
-- A template file carrying oneTimeCustomers is checked against salesOrders, as the registry requires.
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.oneTimeCustomers', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.salesOrders"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin association template names every feature, oneTimeCustomers among them (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionNotices":false,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the money level's invoices step lists oneTimeCustomers (dart run tool/build_setup_steps.dart)
-- restates 1249
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1253);
