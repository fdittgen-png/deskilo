-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more header key, `currency`, which every save of an order writes; one more key, `currency`, on every revision of
--  the order's JSON; a line naming a currency of its own is refused, which no app of the last release sends. An app of
--  the last release saves, lists and reads orders as before: it sends no currency, so its orders are in the business's
--  currency, as they always were, and a save that sends no header keeps the currency stored.)
--
-- An order states its currency: every line is priced in it and it is fixed once the order was confirmed.
--
-- The currency is a header field of the revision (the header store of 1240), the key `currency`, and not a column: a
-- later field of the order's header is a key of the store, as its rules ask. Every save writes it: the currency sent,
-- else the one the draft states, else the one the order was confirmed in, else the business's. An amendment carries it
-- into the new draft and an order made from a quote states the business's currency, the quote's own. The confirmation
-- freezes it in the revision's header beside the totals, which the issuer then prices in the same currency.
--
-- No order is in another currency than the business's yet: such a currency is refused, unless the order was confirmed
-- in it before the business's currency changed (a business changes its currency only before it issued anything). A line
-- has no currency of its own. Once the order was confirmed its currency is fixed, also in an amended draft; and an
-- amended draft the issuer would price in another currency than the order's is not confirmed.
--
-- A revision written before this file has no `currency` key and is never rewritten: its readers state the currency its
-- frozen totals name, else the business's (customer_order_revision_currency).
--
-- Refusals, all of existing codes: DKQ06 `currency` for a currency that is no code of the reference, is not the
-- business's, or that the issuer does not price in at confirmation; DKQ06 `line_<n>_currency` for a line naming one;
-- DKQ03 `currency` for a currency changed after the first confirmation.

-- ── the header key of the currency ───────────────────────────────────────────────────────────────────────────────────
-- The header [p_header] of an order of [p_workspace_id], cleaned: '{}' for none; refused (DKQ06) when it is no object,
-- names a key no step defined or gives a key of the wrong shape. The three keys of the order's kind (order_type,
-- returns_order_id, project_id) are checked here and returned out of the header: they are columns of the order, which
-- customer_order_type_set writes, so the revision's header never holds a second copy of them. The currency is a code
-- of the currency reference, written as the reference writes it (DKQ06 `currency`); whether the order may be in it is
-- decided by customer_order_currency_set, which knows the order. A key sent as JSON null is let through: the save reads
-- it as the removal of that key (for a kind key: its default; for the currency: the order's).
-- restates 1242
create or replace function public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_key text;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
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
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header - 'order_type' - 'returns_order_id' - 'project_id';
end;
$fn$;
-- restating keeps the grants, and the lint asks every created function to say who may not run it
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

-- ── the currency a revision is in ────────────────────────────────────────────────────────────────────────────────────
-- The currency of the order revision [p_rev]: the one its header states; for a revision written before the currency
-- was stated, the one its frozen totals name (the issuer's of that day), else the business's. Every reader of an
-- order's currency reads it here, so no older row needs a rewrite.
create or replace function public.customer_order_revision_currency(p_rev public.customer_order_revisions)
returns text
language sql stable set search_path = public as $fn$
  select coalesce(p_rev.header ->> 'currency', p_rev.frozen #>> '{totals,currency}',
                  (select w.currency_code from public.workspaces w where w.id = p_rev.workspace_id));
$fn$;
revoke execute on function public.customer_order_revision_currency(public.customer_order_revisions)
  from public, anon, authenticated;

-- ── the currency written on the draft ────────────────────────────────────────────────────────────────────────────────
-- The draft revision [p_rev] of the order [p_order] of [p_workspace_id], just saved (its header merged), with the
-- currency it is in written in its header: the one the header states, else the one the order was confirmed in, else
-- the business's. Refused: a currency other than the one the order was confirmed in (DKQ03 `currency`: it is fixed from
-- the first confirmation on); a currency other than the business's that the order was never confirmed in (DKQ06
-- `currency`: no order is in another currency yet). Answers the revision as written.
create or replace function public.customer_order_currency_set(p_workspace_id uuid, p_order public.customer_orders,
  p_rev public.customer_order_revisions)
returns public.customer_order_revisions
language plpgsql set search_path = public as $fn$
declare
  v_business text;
  v_fixed text;
  v_currency text;
  v_rev public.customer_order_revisions := p_rev;
begin
  select w.currency_code into v_business from public.workspaces w where w.id = p_workspace_id;
  -- the currency the order was confirmed in: its newest confirmed revision's, null while it never was
  select public.customer_order_revision_currency(r) into v_fixed
    from public.customer_order_revisions r
   where r.order_id = p_order.id and r.status = 'confirmed'
   order by r.revision desc limit 1;
  v_currency := coalesce(p_rev.header ->> 'currency', v_fixed, v_business);
  if v_fixed is not null and v_currency <> v_fixed then
    raise exception 'an order keeps its currency once it was confirmed' using errcode = 'DKQ03', detail = 'currency';
  end if;
  -- the currency the order was confirmed in stays allowed after the business's changed: an amendment must still be
  -- saved in it
  if v_currency <> v_business and v_currency is distinct from v_fixed then
    raise exception 'an order is in the business''s currency' using errcode = 'DKQ06', detail = 'currency';
  end if;
  if (p_rev.header ->> 'currency') is distinct from v_currency then
    update public.customer_order_revisions
       set header = header || jsonb_build_object('currency', v_currency)
     where id = p_rev.id returning * into v_rev;
  end if;
  return v_rev;
end;
$fn$;
revoke execute on function public.customer_order_currency_set(uuid, public.customer_orders, public.customer_order_revisions)
  from public, anon, authenticated;

-- ── the commands: the save, the amendment and the order of a quote state the currency ────────────────────────────────
-- Patched at their anchors rather than restated: each change is a few lines of a longer body.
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
  -- the save refuses a line's own currency, then writes the draft's currency once the draft is written
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)'::regprocedure),
    $o$  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
$o$,
    $n$  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order has one currency: a line naming its own is refused, even when it names the order's; the lines were
  -- cleaned above, so they are an array
  v_chk := array(select 'line_' || x.pos || '_currency' from jsonb_array_elements(p_lines) with ordinality x(e, pos)
                  where jsonb_typeof(x.e) = 'object' and x.e ? 'currency' order by x.pos);
  if cardinality(v_chk) > 0 then
    raise exception 'an order line has no currency of its own' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
$n$);
  if v_def is null then raise exception '1243: save_customer_order_draft_v1 header anchor is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
$o$,
    $n$  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
$n$);
  if v_def is null then raise exception '1243: save_customer_order_draft_v1 kind anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the amendment's draft states the currency of the revision it copies, also of one written before the currency was
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.amend_customer_order_v1(uuid, uuid)'::regprocedure),
    $o$v_last.payment_term_profile_id, v_last.header)$o$,
    $n$v_last.payment_term_profile_id,
          v_last.header || jsonb_build_object('currency', public.customer_order_revision_currency(v_last)))$n$);
  if v_def is null then raise exception '1243: amend_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a quote is in the business's currency, and so is its order
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.create_order_from_quote_v1(uuid, uuid)'::regprocedure),
    $o$(order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines, payment_term_profile_id)$o$,
    $n$(order_id, workspace_id, revision, ordered_on, buyer_reference, notes, lines, payment_term_profile_id, header)$n$);
  if v_def is null then raise exception '1243: create_order_from_quote_v1 columns anchor is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$          v_rev.payment_term_profile_id)
$o$,
    $n$          v_rev.payment_term_profile_id,
          jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)))
$n$);
  if v_def is null then raise exception '1243: create_order_from_quote_v1 values anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the confirmation freezes the currency, and refuses an order the issuer would price in another one ───────────────
-- Confirms the draft revision [p_revision] of the order [p_order_id] of [p_workspace_id] at the version
-- [p_expected_version] the issuer read: it is priced by the real issuer (a dry run), frozen with its header, its lines
-- and its totals, and it takes the order's number at the first confirmation; an earlier confirmed revision is
-- superseded. A revision confirmed already answers `replayed` and writes nothing. Refused: an unknown order or revision
-- (DKQ01), an order no longer draft or confirmed (DKQ03), a stale draft (DKQ02), a return order taking back more than
-- is left (DKQ12), an incomplete order (DKQ06 naming what) and, from 1243, an order whose currency is not the one the
-- issuer prices in (DKQ06 `currency`): the frozen totals are always in the order's currency. Restated whole: a third
-- patch of its body would be one too many to read.
-- restates 1115
create or replace function public.confirm_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer,
  p_expected_version integer)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_dry jsonb;
  v_frozen jsonb;
  v_currency text;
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
  if v_o.order_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, v_rev.lines);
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
  -- the totals are priced in the business's currency: an order stated in another one is not confirmed, so the
  -- frozen totals are always in the order's currency. A draft saved before the currency was stated is in the one the
  -- order was confirmed in, else the business's.
  v_currency := coalesce(v_rev.header ->> 'currency',
    (select public.customer_order_revision_currency(r) from public.customer_order_revisions r
      where r.order_id = v_o.id and r.status = 'confirmed' order by r.revision desc limit 1),
    (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  if v_currency is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06',
      detail = 'currency';
  end if;
  v_rev.header := v_rev.header || jsonb_build_object('currency', v_currency);
  v_frozen := jsonb_build_object(
    'reference', v_o.reference, 'revision', v_rev.revision, 'subject_id', v_o.subject_member_id,
    'ordered_on', v_rev.ordered_on, 'requested_on', v_rev.requested_on,
    'buyer_reference', v_rev.buyer_reference, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'header', v_rev.header,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_order_revisions r
     set superseded_at = now()
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  update public.customer_order_revisions set
    status = 'confirmed', frozen = v_frozen, header = v_rev.header,
    confirmed_at = now(), confirmed_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_orders set status = 'confirmed' where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end;
$fn$;
revoke execute on function public.confirm_customer_order_v1(uuid, uuid, integer, integer) from public, anon;
grant execute on function public.confirm_customer_order_v1(uuid, uuid, integer, integer) to authenticated;

-- ── every revision of the order's JSON says its currency ─────────────────────────────────────────────────────────────
-- The order [o] as its readers answer it: its kind, its state, its revisions (a confirmed one as it was frozen) with
-- their header and, from 1243, the currency each is in (customer_order_revision_currency: the one its header states,
-- for an older revision its totals' or the business's), its invoice and whether goods are left to deliver. Every row of
-- the list is this JSON, so the list says each order's currency too. Restated whole: a third patch of its body would be
-- one too many to read.
-- restates 1161
create or replace function public.customer_order_json(o public.customer_orders)
returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        'currency', public.customer_order_revision_currency(r),
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
         and e ->> 'supply' = 'goods'
         and (e ->> 'quantity')::numeric > coalesce((
               select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
                where g.line_id::text = e ->> 'line_id'), 0)));
$fn$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1243);
