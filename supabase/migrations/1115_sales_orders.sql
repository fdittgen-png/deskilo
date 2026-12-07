-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables, a new feature, a new number series; the series defaults restated whole; the builtin template and the
--  setup levels restated as generated)
--
-- #4623 SO1 -- the sales order: what a billing customer ordered, between the quote and the invoice. Its shape is the
-- customer quote's (0828), so both documents read the same way.
--   customer_orders             the order of one billing customer (members.id): its reference from the `order` series
--                               (ORD-), taken at the first confirmation; draft -> confirmed -> invoiced | cancelled.
--                               `origin_quote_id` names the quote it came from (SO2), at most one order per quote.
--   customer_order_revisions    its content: the lines (the quote's line contract, its cleaner and the catalogue check),
--                               the delivery date asked for, the customer's own reference, a note. Editable only while a
--                               draft, at an expected `draft_version`; CONFIRMING freezes the exact content with the
--                               totals the real issuer computes (a rolled-back dry run, as a quote's send) and its digest.
--                               A change after confirmation is a new revision (amend), confirmed in its turn.
--   save_customer_order_draft_v1, confirm_customer_order_v1, amend_customer_order_v1, cancel_customer_order_v1,
--   discard_customer_order_draft_v1   issueInvoices (the issuer of the business), in the app only;
--   customer_orders_v1, customer_order_v1   issueInvoices or viewFinances, as the quotes.
-- An order writes no receivable, payment, posting or stock movement: the goods leave at their delivery (SO4), the
-- receivable is born at the invoice (SO3), through the commands that exist.
-- Refusals, the codes of the quotes (the app reads them already): DKQ07 by an assistant; DKQ10 the feature off; DKQ01 an unknown order or revision; DKQ02 the draft changed
-- since it was read; DKQ03 not in this state (confirm a cancelled order, cancel an invoiced one, edit without a draft,
-- a customer changed); DKQ05 a confirmed revision or a confirmed order is never edited or deleted; DKQ06 what is
-- missing (the quote's cleaner: `line_<n>_<field>`, `requested_on`); DKN01 a caller without the rights.

-- ── 1. the feature (salesOrders, under the billing customers, off by default) ──
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('salesOrders', 'billingCustomers', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 2. the order series ──
-- restates 0828
create or replace function public.number_sequence_defaults(p_journal text)
returns table (prefix text, date_part text, reset text)
language sql immutable as $fn$
  select case p_journal when 'invoice' then 'INV-' when 'credit_note' then 'CN-'
                        when 'vat_declaration' then 'DECL-' when 'member' then 'M-'
                        when 'payment' then 'PAY-' when 'quote' then 'QUO-' when 'order' then 'ORD-' else '' end,
         case p_journal when 'member' then 'none' else 'year' end,
         case p_journal when 'member' then 'never' else 'yearly' end;
$fn$;
revoke execute on function public.number_sequence_defaults(text) from public, anon;
grant execute on function public.number_sequence_defaults(text) to authenticated, service_role;

-- ── 3. the tables ──
create table public.customer_orders (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  subject_member_id uuid not null,
  reference text,
  status text not null default 'draft' check (status in ('draft', 'confirmed', 'invoiced', 'cancelled')),
  origin_quote_id uuid,
  cancelled_at timestamptz,
  cancel_reason text not null default '' check (char_length(cancel_reason) <= 500),
  foreign key (workspace_id, subject_member_id) references public.members (workspace_id, id) on delete restrict,
  foreign key (workspace_id, origin_quote_id) references public.customer_quotes (workspace_id, id) on delete restrict,
  unique (workspace_id, id),
  check (status = 'draft' or reference is not null),
  check ((status = 'cancelled') = (cancelled_at is not null))
);
select public.ensure_system_columns('customer_orders');
create unique index customer_orders_reference_key
  on public.customer_orders (workspace_id, reference) where reference is not null;
create unique index customer_orders_one_per_quote
  on public.customer_orders (origin_quote_id) where origin_quote_id is not null;
create index customer_orders_workspace_idx on public.customer_orders (workspace_id, status);

create table public.customer_order_revisions (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null,
  workspace_id uuid not null,
  revision integer not null check (revision >= 1),
  status text not null default 'draft' check (status in ('draft', 'confirmed')),
  draft_version integer not null default 1 check (draft_version >= 1),
  ordered_on date not null,
  requested_on date,
  buyer_reference text not null default '' check (char_length(buyer_reference) <= 120),
  notes text not null default '' check (char_length(notes) <= 2000),
  lines jsonb not null default '[]'::jsonb check (jsonb_typeof(lines) = 'array'),
  frozen jsonb,
  content_digest text,
  confirmed_at timestamptz,
  confirmed_by_member_id uuid,
  superseded_at timestamptz,
  unique (order_id, revision),
  unique (workspace_id, id),
  foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete restrict,
  check (requested_on is null or requested_on >= ordered_on),
  check ((status = 'confirmed') = (confirmed_at is not null and frozen is not null and content_digest is not null))
);
select public.ensure_system_columns('customer_order_revisions');
create index customer_order_revisions_order_idx on public.customer_order_revisions (order_id, revision);

-- ── 4. who reads them ──
create or replace function public.customer_orders_readable(p_workspace uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select auth.uid() is not null and not public.mcp_is_delegated()
     and public.feature_effective(p_workspace, 'salesOrders') is true
     and (public.has_permission(p_workspace, 'issueInvoices')
          or public.has_permission(p_workspace, 'viewFinances'));
$fn$;
revoke execute on function public.customer_orders_readable(uuid) from public, anon;
grant execute on function public.customer_orders_readable(uuid) to authenticated;

alter table public.customer_orders enable row level security;
revoke all on public.customer_orders from public, anon, authenticated;
grant select on public.customer_orders to authenticated;
create policy customer_orders_read on public.customer_orders for select to authenticated
  using (public.customer_orders_readable(workspace_id));
create policy mcp_delegated_deny on public.customer_orders as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());

alter table public.customer_order_revisions enable row level security;
revoke all on public.customer_order_revisions from public, anon, authenticated;
grant select on public.customer_order_revisions to authenticated;
create policy customer_order_revisions_read on public.customer_order_revisions for select to authenticated
  using (public.customer_orders_readable(workspace_id));
create policy mcp_delegated_deny on public.customer_order_revisions as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());

-- ── 5. what never changes ──
-- A CONFIRMED revision is its frozen content: only `superseded_at` may be set (when a newer revision is confirmed), and
-- it is never deleted. An order that was ever confirmed is never deleted.
create or replace function public.customer_order_frozen() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if tg_table_name = 'customer_order_revisions' then
    if tg_op = 'DELETE' then
      if old.status = 'confirmed' then
        raise exception 'a confirmed revision is never deleted' using errcode = 'DKQ05';
      end if;
      return old;
    end if;
    if old.status = 'confirmed' and (
         (to_jsonb(new) - 'superseded_at' - public.system_column_names())
         is distinct from (to_jsonb(old) - 'superseded_at' - public.system_column_names())) then
      raise exception 'a confirmed revision cannot be edited: amend the order' using errcode = 'DKQ05';
    end if;
    return new;
  end if;
  if old.status <> 'draft' or exists (
       select 1 from public.customer_order_revisions r where r.order_id = old.id and r.status = 'confirmed') then
    raise exception 'an order that was confirmed is never deleted' using errcode = 'DKQ05';
  end if;
  return old;
end
$fn$;
revoke execute on function public.customer_order_frozen() from public, anon, authenticated;
create trigger customer_order_revisions_frozen before update or delete on public.customer_order_revisions
  for each row execute function public.customer_order_frozen();
create trigger customer_orders_frozen before delete on public.customer_orders
  for each row execute function public.customer_order_frozen();

-- ── 6. helpers ──
-- The issuer of the business (the right to issue), never an assistant.
create or replace function public.customer_order_actor(p_workspace uuid) returns public.members
language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null then raise exception 'only the issuer of the business writes an order' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'orders are written in the app, not by an assistant' using errcode = 'DKQ07';
  end if;
  if public.feature_effective(p_workspace, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  return public.issuing_member(p_workspace);
end
$fn$;
revoke execute on function public.customer_order_actor(uuid) from public, anon, authenticated;

create or replace function public.customer_order_json(o public.customer_orders) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id, 'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- ── 7. the commands ──
-- Create (p_order_id null) or edit the working draft revision at its expected version. Returns {order_id, revision,
-- version}. The lines are the quote's line contract, cleaned and checked against the catalogue as a quote's are.
create or replace function public.save_customer_order_draft_v1(
  p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid,
  p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_lines jsonb;
  v_on date;
  v_chk text[];
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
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
    insert into public.customer_order_revisions
      (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines)
    values (v_o.id, p_workspace_id, 1, v_on, p_requested_on, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_notes), ''), v_lines)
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
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end
$fn$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb)
  from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb)
  to authenticated;

-- Confirm: freeze the working revision. The real issuer's dry run gives the totals; what it says is missing refuses
-- the confirmation. The first confirmation takes the order's reference. Confirming again answers the same revision.
create or replace function public.confirm_customer_order_v1(
  p_workspace_id uuid, p_order_id uuid, p_revision integer, p_expected_version integer)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_dry jsonb;
  v_frozen jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.revision = p_revision for update;
  if v_rev.id is null then raise exception 'unknown revision' using errcode = 'DKQ01'; end if;
  if v_rev.status = 'confirmed' then
    return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                              'revision', v_rev.revision, 'replayed', true);
  end if;
  if v_o.status not in ('draft', 'confirmed') then
    raise exception 'this order can no longer be confirmed' using errcode = 'DKQ03';
  end if;
  if v_rev.draft_version is distinct from p_expected_version then
    raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
  end if;
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id,
                                         v_rev.lines, v_rev.ordered_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if v_o.reference is null then
    update public.customer_orders
       set reference = public.next_document_number(p_workspace_id, 'order')
     where id = v_o.id returning * into v_o;
  end if;
  v_frozen := jsonb_build_object(
    'reference', v_o.reference, 'revision', v_rev.revision, 'subject_id', v_o.subject_member_id,
    'ordered_on', v_rev.ordered_on, 'requested_on', v_rev.requested_on,
    'buyer_reference', v_rev.buyer_reference, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_order_revisions r
     set superseded_at = now()
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  update public.customer_order_revisions set
    status = 'confirmed', frozen = v_frozen, confirmed_at = now(), confirmed_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_orders set status = 'confirmed' where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end
$fn$;
revoke execute on function public.confirm_customer_order_v1(uuid, uuid, integer, integer) from public, anon;
grant execute on function public.confirm_customer_order_v1(uuid, uuid, integer, integer) to authenticated;

-- A new draft revision of a CONFIRMED order, from the current confirmed one: the same lines and line identities. The
-- order stays confirmed (as its current revision says) until the new revision is confirmed or discarded.
create or replace function public.amend_customer_order_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
  v_last public.customer_order_revisions;
  v_new public.customer_order_revisions;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is amended' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft') then
    raise exception 'an amendment is already open' using errcode = 'DKQ03';
  end if;
  select * into v_last from public.customer_order_revisions r
   where r.order_id = v_o.id order by r.revision desc limit 1;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines)
  values (v_o.id, v_o.workspace_id, v_last.revision + 1, v_last.ordered_on, v_last.requested_on,
          v_last.buyer_reference, v_last.notes, v_last.frozen -> 'lines_input')
  returning * into v_new;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_new.revision, 'version', v_new.draft_version);
end
$fn$;
revoke execute on function public.amend_customer_order_v1(uuid, uuid) from public, anon;
grant execute on function public.amend_customer_order_v1(uuid, uuid) to authenticated;

-- Cancel a confirmed order that was not invoiced, with the reason given. Nothing financial ever existed for it. An
-- open amendment is discarded with it.
create or replace function public.cancel_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare v_o public.customer_orders;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order that was not invoiced is cancelled' using errcode = 'DKQ03';
  end if;
  if char_length(coalesce(btrim(p_reason), '')) > 500 then
    raise exception 'the reason is too long' using errcode = 'DKQ06', detail = 'reason';
  end if;
  delete from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft';
  update public.customer_orders
     set status = 'cancelled', cancelled_at = now(), cancel_reason = coalesce(btrim(p_reason), '')
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'status', 'cancelled');
end
$fn$;
revoke execute on function public.cancel_customer_order_v1(uuid, uuid, text) from public, anon;
grant execute on function public.cancel_customer_order_v1(uuid, uuid, text) to authenticated;

-- Discard an unconfirmed draft: a draft order entirely, or the open amendment of a confirmed one.
create or replace function public.discard_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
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
  if v_o.status = 'draft' then delete from public.customer_orders where id = v_o.id; end if;
  return jsonb_build_object('order_id', v_o.id, 'discarded', true);
end
$fn$;
revoke execute on function public.discard_customer_order_draft_v1(uuid, uuid) from public, anon;
grant execute on function public.discard_customer_order_draft_v1(uuid, uuid) to authenticated;

-- ── 8. the readers ──
create or replace function public.customer_orders_v1(p_workspace_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  return coalesce((select jsonb_agg(public.customer_order_json(o) order by o.created_datetime desc, o.id)
                     from public.customer_orders o where o.workspace_id = p_workspace_id), '[]'::jsonb);
end
$fn$;
revoke execute on function public.customer_orders_v1(uuid) from public, anon;
grant execute on function public.customer_orders_v1(uuid) to authenticated;

create or replace function public.customer_order_v1(p_workspace_id uuid, p_order_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare v_o public.customer_orders;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  return public.customer_order_json(v_o);
end
$fn$;
revoke execute on function public.customer_order_v1(uuid, uuid) from public, anon;
grant execute on function public.customer_order_v1(uuid, uuid) to authenticated;

-- ── 9. the workspace export carries the orders (as the quotes, under exportData) ──
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_orders', null),
('customer_order_revisions', null);
-- END EXPORT TABLE ROWS

-- ── 10. the generated restatements (this item owns them in its batch) ──
-- the builtin association template names every feature, salesOrders among them (dart run tool/build_builtin_templates.dart)
-- restates 1110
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionPasses":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- the template field of the new feature
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.salesOrders', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.billingCustomers"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the setup levels name salesOrders among the invoices (dart run tool/build_setup_steps.dart)
-- restates 1110
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1115);
