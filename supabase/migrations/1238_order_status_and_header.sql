-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column with a default; save_customer_order_draft_v1 and customer_orders_v1 dropped and created again with
--  defaulted parameters only; two keys more in the order's JSON; one new reader. An app of the last release saves and
--  reads orders as before: its save sends no header and keeps the stored one, its list call answers the same array.)
--
-- Where an order stands, and the header store every later field of an order lives in.
--
-- The header store. customer_order_revisions.header is one jsonb object; a later header field of the order is a key of
-- it, never a column, an argument or a repository method. customer_order_header_clean keeps the keys it knows, each
-- validated, and refuses any other (DKQ06, detail `header.<key>`); it knows none yet. save_customer_order_draft_v1
-- takes it as p_header: null keeps the stored header (an older app sends none), an object is merged into it and a key
-- sent as JSON null removes that key. The confirmation freezes it whole into `frozen` and so into its digest, the
-- amendment copies it to the new draft, customer_order_json returns it on every revision. A revision confirmed before
-- this file has `{}`: every reader states the default of a key it does not find.
--
-- The status. The stored states do not change (draft, confirmed, invoiced, cancelled); the app shows `draft` as Open.
--   * customer_orders_v1 gains an optional status filter and, asked with p_counts, answers
--     {orders, counts {draft, confirmed, invoiced, cancelled}}, the counts over every order of the business. Asked as
--     before it answers the same array. A filter on a state the server does not store is refused (DKQ06, `status`).
--   * Each order says has_open_change: a confirmed order with an open draft revision (an amendment not yet confirmed
--     or discarded).
--   * customer_order_history_v1 reads who moved an order and when from the rows the commands already write: its
--     creation, each amendment, each confirmation with its revision, each delivery, its invoicing with the invoice
--     number, its cancellation with the reason. No table holds the events.
-- The transitions themselves are unchanged; pgTAP 872 pins the whole table.

-- ── the header store ─────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a revision reads its header, as its other fields)
alter table public.customer_order_revisions
  add column header jsonb not null default '{}'::jsonb check (jsonb_typeof(header) = 'object');

-- The header [p_header] of an order of [p_workspace_id], cleaned: '{}' for none; refused (DKQ06) when it is no object or
-- names a key no step defined. A step that adds a header field adds its key here, with its validation, before the
-- refusal of the unknown; the workspace is there for a key that is checked against the business's own data.
create or replace function public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_key text;
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  -- A key sent as JSON null is let through: the save reads it as the removal of that key.
  for v_key in select jsonb_object_keys(p_header) loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header;
end;
$fn$;
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

-- The working draft takes a header. Dropped first: a defaulted parameter added beside the old signature would make
-- every call of the nine arguments ambiguous between two functions.
drop function if exists public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb);
-- restates 1115
create or replace function public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid,
  p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text,
  p_notes text, p_lines jsonb, p_header jsonb default null)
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
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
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
      (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, header)
    values (v_o.id, p_workspace_id, 1, v_on, p_requested_on, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_notes), ''), v_lines,
            (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
               from jsonb_each(v_header) e where e.value <> 'null'::jsonb))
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
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end;
$fn$;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)
  from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)
  to authenticated;

-- ── the confirmation freezes the header, the amendment copies it, the order returns it ───────────────────────────────
-- Patched at their anchors rather than restated: each change is one key or one column of a longer body.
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
  -- the header joins the frozen content, so the digest covers it and a confirmed revision never changes it
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$    'lines_input', v_rev.lines,
$o$,
    $n$    'lines_input', v_rev.lines,
    'header', v_rev.header,
$n$);
  if v_def is null then raise exception '1238: confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the new draft starts from the header of the revision in force, as from its lines
  v_def := pg_get_functiondef('public.amend_customer_order_v1(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$lines, payment_term_profile_id)
$o$,
    $n$lines, payment_term_profile_id, header)
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_last.frozen -> 'lines_input', v_last.payment_term_profile_id)
$o$,
    $n$v_last.frozen -> 'lines_input', v_last.payment_term_profile_id, v_last.header)
$n$);
  if v_def is null then raise exception '1238: amend_customer_order_v1 anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
$o$,
    $n$    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$        'payment_term_profile_id', r.payment_term_profile_id,
$o$,
    $n$        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
$n$);
  if v_def is null then raise exception '1238: customer_order_json anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the list: a status filter and the count per state ────────────────────────────────────────────────────────────────
drop function if exists public.customer_orders_v1(uuid);
-- The orders of [p_workspace_id], newest first, those in [p_status] only when it is given. Without [p_counts] the
-- answer is the array an app of the last release reads; with it, {orders, counts}: one count per stored state over
-- every order of the business, so the filter chips say how many each holds whichever one is chosen.
-- restates 1115
create or replace function public.customer_orders_v1(p_workspace_id uuid, p_status text default null,
  p_counts boolean default false)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_orders jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if p_status is not null and p_status not in ('draft', 'confirmed', 'invoiced', 'cancelled') then
    raise exception 'an order is draft, confirmed, invoiced or cancelled' using errcode = 'DKQ06', detail = 'status';
  end if;
  v_orders := coalesce((select jsonb_agg(public.customer_order_json(o) order by o.created_datetime desc, o.id)
                          from public.customer_orders o
                         where o.workspace_id = p_workspace_id and (p_status is null or o.status = p_status)),
                       '[]'::jsonb);
  if p_counts is not true then
    return v_orders;
  end if;
  return jsonb_build_object('orders', v_orders, 'counts', (
    select jsonb_build_object(
             'draft', count(*) filter (where o.status = 'draft'),
             'confirmed', count(*) filter (where o.status = 'confirmed'),
             'invoiced', count(*) filter (where o.status = 'invoiced'),
             'cancelled', count(*) filter (where o.status = 'cancelled'))
      from public.customer_orders o where o.workspace_id = p_workspace_id));
end;
$fn$;
revoke execute on function public.customer_orders_v1(uuid, text, boolean) from public, anon;
grant execute on function public.customer_orders_v1(uuid, text, boolean) to authenticated;

-- ── the history ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- Who moved the order [p_order_id] and when, oldest first: read from the columns the commands write, so it holds for
-- every order ever written and needs no table of its own. Each event names the member who acted and that person's
-- name. Refused like the order's own read: DKN01 without a right to issue or to read finances (and to an assistant
-- session), DKQ01 for an order the business does not hold.
create or replace function public.customer_order_history_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  return coalesce((
    select jsonb_agg(
             jsonb_build_object('kind', e.kind, 'at', e.at, 'member_id', e.member_id,
               'actor', (select coalesce(nullif(btrim(public.profile_person_name(p)), ''), nullif(btrim(p.display_name), ''))
                           from public.members m join public.profiles p on p.id = m.user_id
                          where m.id = e.member_id and m.workspace_id = p_workspace_id))
             || jsonb_strip_nulls(jsonb_build_object('revision', e.revision, 'reason', e.reason,
                  'delivery_id', e.delivery_id, 'invoice_id', e.invoice_id, 'invoice_number', e.invoice_number))
             -- Rows a single transaction writes share one instant; the rank keeps the story's own order among them:
             -- an amendment before its confirmation, a delivery and the invoicing after the confirmation they follow.
             order by e.at, e.rank, e.delivery_id)
      from (
        -- the creation and an amendment are stamped with the account that wrote the row: its member here
        select 'created' as kind, v_o.created_datetime as at, 0 as rank,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = v_o.created_by_user limit 1) as member_id,
               1 as revision, null::text as reason, null::uuid as delivery_id, null::uuid as invoice_id,
               null::text as invoice_number
        union all
        select 'amended', r.created_datetime, 2 * r.revision - 1,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = r.created_by_user limit 1),
               r.revision, null, null, null, null
          from public.customer_order_revisions r where r.order_id = v_o.id and r.revision > 1
        union all
        select 'confirmed', r.confirmed_at, 2 * r.revision, r.confirmed_by_member_id, r.revision, null, null, null, null
          from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'confirmed'
        union all
        select 'delivered', d.delivered_at, 1000000, d.delivered_by_member_id, null, null, d.id, null, null
          from public.goods_deliveries d
         where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id
        union all
        select 'invoiced', i.invoiced_at, 2000000, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
          from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
         where i.order_id = v_o.id
        union all
        -- a cancelled order is written by nothing after its cancellation, so the account that last wrote it cancelled it
        select 'cancelled', v_o.cancelled_at, 3000000,
               (select m.id from public.members m
                 where m.workspace_id = p_workspace_id and m.user_id = v_o.modified_by_user limit 1),
               null, v_o.cancel_reason, null, null, null
         where v_o.cancelled_at is not null
      ) e), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.customer_order_history_v1(uuid, uuid) from public, anon;
grant execute on function public.customer_order_history_v1(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1238);
