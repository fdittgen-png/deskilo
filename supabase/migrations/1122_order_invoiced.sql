-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new table, two nullable columns, two new commands; customer_order_frozen, amend_customer_order_v1,
--  create_order_from_quote_v1 and customer_order_json restated; set_document_payment_terms_v1 patched by anchor to name
--  an order's terms; an app of the last release never invoices an order and reads no new key)
--
-- #4623 SO3 -- a confirmed order is invoiced, whole and once.
--   * prepare_order_invoice_v1 writes the invoice draft of a CONFIRMED order (one per order ever) from the revision in
--     force -- its lines with their identities, the customer's reference as the purchase order, its payment terms --
--     for the service and due dates the issuer states, and the real issuer's preview of it. Nothing is issued. The
--     answer has the shape of a quote's conversion (accepted_total_cents is the total the order froze).
--   * invoice_customer_order_v1 issues it through the standalone issuer (#4165) with its durable request identity. The
--     order row is the lock: two invoicings meet there and the second answers the first's invoice; a lost answer asked
--     again answers it too. A changed invoice context (total or tax facts differing from what the order froze) needs
--     the reviewed digest of exactly what would be issued (DKQ08). customer_order_invoicings makes "an order is
--     invoiced at most once" hold whatever the request id.
--   * The order becomes `invoiced`; its quote, when it came from one, becomes `converted`, with its conversion naming
--     the same invoice: one quote, one initial invoice.
--   * An order with an open amendment is not invoiced (confirm or discard it first); a draft, cancelled or invoiced
--     order is refused with its reason.
--   * #4712 -- an order's revision may name a payment-term profile of the business (set_document_payment_terms_v1 with
--     'order', while the revision is a draft); an order made from a quote takes the accepted revision's; an amendment
--     starts from the one in force; the invoice takes the order's.
--   * The invoice draft of an order changes only through the order (order_draft_guard, DKQ09).
--   * An order and its revisions go with their business, as the quotes do (0843): the guards let a row go when its
--     business no longer exists. An invoiced order keeps its invoice, which is retained.

-- ── 1. the orders go with their business ──────────────────────────────────────────────────────────────
-- restates 1115: the guard lets a row go when its business no longer exists, and an invoicing never changes
create or replace function public.customer_order_frozen() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if tg_table_name = 'customer_order_invoicings' then
    raise exception 'an invoicing is never changed' using errcode = 'DKQ05';
  end if;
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

alter table public.customer_order_revisions
  drop constraint customer_order_revisions_workspace_id_order_id_fkey,
  add constraint customer_order_revisions_workspace_id_order_id_fkey
    foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete cascade;
alter table public.customer_orders
  drop constraint customer_orders_workspace_id_origin_quote_id_fkey,
  add constraint customer_orders_workspace_id_origin_quote_id_fkey
    foreign key (workspace_id, origin_quote_id) references public.customer_quotes (workspace_id, id) on delete cascade;

-- ── 2. an order names its payment terms ───────────────────────────────────────────────────────────────
-- audience: all row readers (who reads an order reads the terms it names; who reads an invoice draft, its order)
alter table public.customer_order_revisions
  add column payment_term_profile_id uuid references public.payment_term_profiles (id) on delete restrict;

-- ── 3. the one invoicing of an order ──────────────────────────────────────────────────────────────────
create table public.customer_order_invoicings (
  order_id uuid primary key,
  workspace_id uuid not null,
  revision_id uuid not null,
  draft_id uuid not null unique,
  invoice_id uuid not null unique,
  line_map jsonb not null default '[]'::jsonb,
  invoiced_by_member_id uuid not null,
  invoiced_at timestamptz not null default now(),
  foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete cascade,
  foreign key (workspace_id, revision_id) references public.customer_order_revisions (workspace_id, id) on delete cascade,
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id) on delete restrict
);
select public.ensure_system_columns('customer_order_invoicings');
-- audience: who issues and who reads the finances, as the orders; written only by invoice_customer_order_v1
select public.ensure_table_guards('public.customer_order_invoicings', array['issueInvoices', 'viewFinances'], null);
create trigger customer_order_invoicings_frozen before update or delete on public.customer_order_invoicings
  for each row execute function public.customer_order_frozen();

-- The invoice draft an order became: one chain from the invoice back to the revision.
alter table public.standalone_invoice_drafts
  add column origin_order_id uuid references public.customer_orders (id) on delete cascade;
create unique index standalone_invoice_drafts_one_per_order
  on public.standalone_invoice_drafts (origin_order_id) where origin_order_id is not null;

create or replace function public.order_draft_guard() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if old.origin_order_id is not null
     and coalesce(current_setting('deskilo.order_invoicing', true), '') is distinct from old.id::text then
    raise exception 'an invoice draft that came from an order changes only through the order' using errcode = 'DKQ09';
  end if;
  if tg_op = 'UPDATE' and new.origin_order_id is distinct from old.origin_order_id then
    raise exception 'the order of an invoice draft never changes' using errcode = 'DKQ09';
  end if;
  return case tg_op when 'DELETE' then old else new end;
end
$fn$;
revoke execute on function public.order_draft_guard() from public, anon, authenticated;
create trigger order_draft_guard before update or delete on public.standalone_invoice_drafts
  for each row execute function public.order_draft_guard();

-- ── 4. the revision in force ──────────────────────────────────────────────────────────────────────────
-- The confirmed revision an order is invoiced from; an open amendment stops it (confirm or discard it first).
create or replace function public.customer_order_in_force(p_order_id uuid) returns public.customer_order_revisions
language plpgsql stable security definer set search_path = public as $fn$
declare v_rev public.customer_order_revisions;
begin
  if exists (select 1 from public.customer_order_revisions r where r.order_id = p_order_id and r.status = 'draft') then
    raise exception 'an amendment is open: confirm or discard it first' using errcode = 'DKQ03';
  end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = p_order_id and r.status = 'confirmed' and r.superseded_at is null;
  return v_rev;
end
$fn$;
revoke execute on function public.customer_order_in_force(uuid) from public, anon, authenticated;

-- ── 5. the invoicing ──────────────────────────────────────────────────────────────────────────────────
-- Prepare: the invoice draft of a CONFIRMED order (one per order ever) and the real issuer's preview of it.
create or replace function public.prepare_order_invoice_v1(
  p_workspace_id uuid, p_order_id uuid, p_service_date date, p_due_on date)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_draft public.standalone_invoice_drafts;
  v_preview jsonb;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'this order was already invoiced' using errcode = 'DKQ03';
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is invoiced' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_order_id = v_o.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is not null
     and (v_draft.subject_member_id is distinct from v_o.subject_member_id or v_draft.lines is distinct from v_rev.lines) then
    -- an amendment confirmed since the last preview: the draft follows the revision in force
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set lines = v_rev.lines, purchase_order = v_rev.buyer_reference
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, origin_order_id,
       payment_term_profile_id)
    values (p_workspace_id, v_o.subject_member_id, p_service_date, p_due_on, v_rev.buyer_reference, v_rev.lines, v_o.id,
            v_rev.payment_term_profile_id)
    returning * into v_draft;
  else
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.order_invoicing', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'order_revision', v_rev.revision,
    'preview', v_preview,
    -- the authoritative difference between what the order froze and what would be issued now
    'accepted_total_cents', v_rev.frozen #>> '{totals,total_cents}',
    'context_changed', (v_preview #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
                       or (v_preview #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$fn$;
revoke execute on function public.prepare_order_invoice_v1(uuid, uuid, date, date) from public, anon;
grant execute on function public.prepare_order_invoice_v1(uuid, uuid, date, date) to authenticated;

-- Invoice: issue the one invoice of a confirmed order. The order row is the lock, so two actors with different request
-- ids meet here and the second gets the first's invoice.
create or replace function public.invoice_customer_order_v1(
  p_workspace_id uuid, p_order_id uuid, p_draft_revision integer, p_request_id uuid,
  p_reviewed_digest text default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_done public.customer_order_invoicings;
  v_draft public.standalone_invoice_drafts;
  v_prep jsonb;
  v_digest text;
  v_res jsonb;
  v_inv public.invoices;
  v_quote_rev uuid;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'a request identity is needed' using errcode = 'DKQ06', detail = 'request_id';
  end if;
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_done from public.customer_order_invoicings i where i.order_id = v_o.id;
  if v_done.order_id is not null then
    select * into v_inv from public.invoices where id = v_done.invoice_id;
    return jsonb_build_object('invoice_id', v_done.invoice_id, 'number', v_inv.number, 'replayed', true);
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is invoiced' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_order_id = v_o.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is null then
    raise exception 'prepare the invoice first' using errcode = 'DKQ03';
  end if;
  if v_draft.revision is distinct from p_draft_revision then
    raise exception 'the invoice draft changed since it was previewed' using errcode = 'DKQ02';
  end if;
  if v_draft.subject_member_id is distinct from v_o.subject_member_id or v_draft.lines is distinct from v_rev.lines then
    raise exception 'the invoice draft no longer matches the order' using errcode = 'DKQ02';
  end if;
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_prep := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.order_invoicing', '', true);
  v_digest := encode(sha256(convert_to(coalesce((v_prep -> 'preview')::text, ''), 'UTF8')), 'hex');
  if jsonb_array_length(v_prep -> 'missing') = 0
     and ((v_prep #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
          or (v_prep #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'))
     and p_reviewed_digest is distinct from v_digest then
    raise exception 'the invoice differs from what the order froze: review it first'
      using errcode = 'DKQ08', detail = v_digest;
  end if;
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_res := public.issue_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision, p_request_id);
  perform set_config('deskilo.order_invoicing', '', true);
  insert into public.customer_order_invoicings
    (order_id, workspace_id, revision_id, draft_id, invoice_id, line_map, invoiced_by_member_id)
  values (v_o.id, p_workspace_id, v_rev.id, v_draft.id, (v_res ->> 'invoice_id')::uuid,
          (select coalesce(jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id')), '[]'::jsonb)
             from jsonb_array_elements(v_rev.lines) l),
          v_actor.id);
  update public.customer_orders set status = 'invoiced' where id = v_o.id;
  -- the quote behind the order: its one initial invoice is this one
  if v_o.origin_quote_id is not null then
    select d.revision_id into v_quote_rev from public.customer_quote_decisions d where d.quote_id = v_o.origin_quote_id;
    insert into public.customer_quote_conversions
      (quote_id, workspace_id, revision_id, draft_id, invoice_id, line_map, converted_by_member_id)
    values (v_o.origin_quote_id, p_workspace_id, v_quote_rev, v_draft.id, (v_res ->> 'invoice_id')::uuid,
            (select coalesce(jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id')), '[]'::jsonb)
               from jsonb_array_elements(v_rev.lines) l),
            v_actor.id);
    update public.customer_quotes set status = 'converted' where id = v_o.origin_quote_id;
  end if;
  return v_res;
end
$fn$;
revoke execute on function public.invoice_customer_order_v1(uuid, uuid, integer, uuid, text) from public, anon;
grant execute on function public.invoice_customer_order_v1(uuid, uuid, integer, uuid, text) to authenticated;

-- ── 6. the terms follow the order ─────────────────────────────────────────────────────────────────────
-- restates 1115: the new revision starts from the terms of the revision in force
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
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id)
  values (v_o.id, v_o.workspace_id, v_last.revision + 1, v_last.ordered_on, v_last.requested_on,
          v_last.buyer_reference, v_last.notes, v_last.frozen -> 'lines_input', v_last.payment_term_profile_id)
  returning * into v_new;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_new.revision, 'version', v_new.draft_version);
end
$fn$;
revoke execute on function public.amend_customer_order_v1(uuid, uuid) from public, anon;
grant execute on function public.amend_customer_order_v1(uuid, uuid) to authenticated;

-- restates 1120: the order takes the accepted revision's terms
create or replace function public.create_order_from_quote_v1(p_workspace_id uuid, p_quote_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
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
    (order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines, payment_term_profile_id)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes, v_rev.lines,
          v_rev.payment_term_profile_id)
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

-- restates 1120: each revision names its terms, and the order its invoice
create or replace function public.customer_order_json(o public.customer_orders) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- ── 7. set_document_payment_terms_v1 (1114) names an order's terms too, by anchor ─────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1122: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.set_document_payment_terms_v1(uuid,text,uuid,uuid)'::regprocedure);
  v_def := pg_temp.anchor_once(v_def,
    E'  v_draft public.standalone_invoice_drafts;\nbegin\n',
    E'  v_draft public.standalone_invoice_drafts;\n  v_order_rev public.customer_order_revisions;\nbegin\n',
    'the declarations');
  v_def := pg_temp.anchor_once(v_def,
    E'  if p_document not in (''quote'', ''invoice_draft'') then\n',
    E'  if p_document not in (''quote'', ''invoice_draft'', ''order'') then\n',
    'the documents');
  v_def := pg_temp.anchor_once(v_def,
    E'  if p_document = ''quote'' then\n    perform public.customer_quote_actor(p_workspace_id);\n  else\n',
    E'  if p_document = ''order'' then\n    perform public.customer_order_actor(p_workspace_id);\n'
    || E'  elsif p_document = ''quote'' then\n    perform public.customer_quote_actor(p_workspace_id);\n  else\n',
    'the actor');
  v_def := pg_temp.anchor_once(v_def,
    E'  if p_document = ''quote'' then\n    select r.* into v_rev from public.customer_quote_revisions r\n',
    E'  -- #4623 SO3: an order names its terms while its revision is a draft\n'
    || E'  if p_document = ''order'' then\n'
    || E'    select r.* into v_order_rev from public.customer_order_revisions r\n'
    || E'      join public.customer_orders o on o.id = r.order_id\n'
    || E'     where o.id = p_document_id and o.workspace_id = p_workspace_id\n'
    || E'     order by r.revision desc limit 1\n'
    || E'     for update of r;\n'
    || E'    if v_order_rev.id is null then raise exception ''unknown order'' using errcode = ''DKQ01''; end if;\n'
    || E'    if v_order_rev.status <> ''draft'' then\n'
    || E'      raise exception ''a confirmed revision cannot be edited: amend the order'' using errcode = ''DKQ05'';\n'
    || E'    end if;\n'
    || E'    update public.customer_order_revisions set payment_term_profile_id = p_profile_id where id = v_order_rev.id;\n'
    || E'    return jsonb_build_object(''document_id'', p_document_id, ''revision'', v_order_rev.revision,\n'
    || E'                              ''payment_term_profile_id'', p_profile_id);\n'
    || E'  end if;\n'
    || E'  if p_document = ''quote'' then\n    select r.* into v_rev from public.customer_quote_revisions r\n',
    'the quote branch');
  execute v_def;
end
$patch$;

-- ── 8. the workspace export carries the invoicings (as the orders, under exportData) ──────────────────
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_order_invoicings', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1122);
