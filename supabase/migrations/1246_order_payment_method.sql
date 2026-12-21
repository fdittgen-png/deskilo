-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column of members, a customer's usual method; one header key, `payment_method`, which a new order takes from
--  its customer; one more key, `payment_method`, on each row of billing_customers_v1 and one, `payment`, in the order's
--  JSON; one new function for the customer's method. record_payment and record_standalone_payment_v1 refuse a method
--  that is not on the list, which no app has sent: an app sends one of its PaymentMethod words or none. An app of the
--  last release records payments and saves, lists and reads orders as before: it sends no method on an order, so a new
--  order takes its customer's, and a save that sends no header keeps it.)
--
-- How an order will be paid, and whether it was.
--
-- The method. The app has always recorded a payment with one word of its PaymentMethod list, and record_payment kept
-- whatever word it was sent, up to 32 letters. That list is the governed one: it is named once, by
-- payment_method_ids(), beside record_payment, and every place that takes a method keeps to it: a recorded payment, a
-- declared payment of standalone invoices, a customer's usual method and an order's method. None is always allowed.
--
-- A customer's usual method is a column of members (a value a later order is filled from), set by the manager of the
-- billing customers through set_customer_payment_method_v1 and read with the customers. An order's method is a header
-- key, `payment_method`, as every later field of the order's header is: a new order takes its customer's usual method
-- unless the issuer names one or names none (the key sent as null), an order made from a quote takes it too, and the
-- confirmation freezes it with the header. An amendment copies the header, so it carries the method; the customer's
-- usual method changed later moves no order.
--
-- The invoice draft of an order and the invoice have no place for a method, and the e-invoice writers state a credit
-- transfer whatever the method: the method stays on the order. Nothing is carried to the invoice.
--
-- The payment. The order's JSON says the state of the payment of its invoice (customer_order_payment): `none` while it
-- has no invoice, else `unpaid`, `partly` or `paid` with what was paid and what is open, read from the match of the
-- invoice that stands. Nothing of it is stored on the order, so it follows the invoice: a payment undone undoes it.
--
-- Refusals, all of existing codes: DKQ06 `payment_method` for an order's or a customer's method that is not on the
-- list; DKC17 `method_unknown` for a declared payment's; P0001 for record_payment's, as its other refusals; DKQ10 when
-- sales orders are off, DKU02, DKN01 and DKU04 as the other commands of the billing customers.

-- ── the governed methods ─────────────────────────────────────────────────────────────────────────────────────────────
-- The words a payment's method may be, in the app's own order (its PaymentMethod list, persisted by name and only ever
-- appended to). One list for every place that takes a method; an empty word or none means no method was said.
create or replace function public.payment_method_ids()
returns text[]
language sql immutable set search_path = public as $fn$
  select array['bank_transfer', 'cash', 'paypal', 'twint', 'card', 'other', 'wero', 'lydia', 'wise'];
$fn$;
revoke execute on function public.payment_method_ids() from public, anon;
-- the column's check runs as whoever writes a members row, a signed-in member among them
grant execute on function public.payment_method_ids() to authenticated;

-- ── a customer's usual method ────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a customer's row reads how it usually pays, as its billing identity)
alter table public.members add column if not exists default_payment_method text
  constraint members_default_payment_method_check
  check (default_payment_method is null or default_payment_method = any (public.payment_method_ids()));
comment on column public.members.default_payment_method is
  'How this customer usually pays: a word of payment_method_ids(), taken by a new order of the customer. Null: none.';

-- Sets the usual method of the billing customer [p_subject] of [p_workspace] to [p_method]: a word of the list, or an
-- empty word or null for none. Answers the customer and the method it now has. Refused: a signed-out caller, an
-- assistant (DKU02) or a member without the right to manage the billing customers (DKN01), as the other commands of the
-- customers; sales orders off (DKQ10: only an order reads it); a subject that is no customer of the business (DKU04); a
-- method off the list (DKQ06 `payment_method`).
create or replace function public.set_customer_payment_method_v1(p_workspace uuid, p_subject uuid, p_method text)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_method text := nullif(p_method, '');
begin
  perform public.billing_manage_guard(p_workspace);
  if public.feature_effective(p_workspace, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
  if not public.billing_customer_ok(p_workspace, p_subject) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if v_method is not null and not (v_method = any (public.payment_method_ids())) then
    raise exception 'a customer pays by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  update public.members set default_payment_method = v_method
   where id = p_subject and workspace_id = p_workspace;
  return jsonb_build_object('subject_id', p_subject, 'payment_method', v_method);
end;
$fn$;
revoke execute on function public.set_customer_payment_method_v1(uuid, uuid, text) from public, anon;
grant execute on function public.set_customer_payment_method_v1(uuid, uuid, text) to authenticated;

-- ── an order's header: its method, and what a new order takes from its customer ─────────────────────────────────────
-- The header [p_header] of an order of [p_workspace_id], cleaned: '{}' for none; refused (DKQ06) when it is no object,
-- names a key no step defined or gives a key of the wrong shape. The three keys of the order's kind (order_type,
-- returns_order_id, project_id) are checked here and returned out of the header: they are columns of the order, which
-- customer_order_type_set writes, so the revision's header never holds a second copy of them. The currency is a code
-- of the currency reference, written as the reference writes it (DKQ06 `currency`); whether the order may be in it is
-- decided by customer_order_currency_set, which knows the order. The method is a word of the governed list (DKQ06
-- `payment_method`). A key sent as JSON null is let through: the save reads it as the removal of that key (for a kind
-- key: its default; for the currency: the order's; for the method: none).
-- restates 1243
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
  -- a word of the governed list; no method is said as null, never as an empty word, so a stored method is always one
  -- a payment could be recorded by
  if coalesce(p_header -> 'payment_method', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'payment_method') <> 'string'
          or not ((p_header ->> 'payment_method') = any (public.payment_method_ids()))) then
    raise exception 'an order is paid by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency'
                                                 - 'payment_method') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return p_header - 'order_type' - 'returns_order_id' - 'project_id';
end;
$fn$;
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;

-- The header keys a new order of the customer [p_subject] of [p_workspace_id] takes from that customer when its first
-- save names none of them: the customer's usual method, when it has one. '{}' when it gives nothing. Read once, when
-- the order is made: the customer's later changes move no order.
create or replace function public.customer_order_header_defaults(p_workspace_id uuid, p_subject uuid)
returns jsonb
language sql stable set search_path = public as $fn$
  select coalesce((select jsonb_strip_nulls(jsonb_build_object('payment_method', m.default_payment_method))
                     from public.members m where m.id = p_subject and m.workspace_id = p_workspace_id), '{}'::jsonb);
$fn$;
revoke execute on function public.customer_order_header_defaults(uuid, uuid) from public, anon, authenticated;

-- Creates an order of the customer [p_subject] ([p_order_id] null) or edits the working draft of [p_order_id] at the
-- version [p_expected_version] the issuer read: its days, references, notes, lines and header. A new order takes the
-- header keys its customer gives (customer_order_header_defaults) that its first save does not name, a key named as
-- null included; a later save sending no header keeps the stored one, a header sent is merged key by key and a key
-- sent as null is removed. Every save states the draft's currency and the order's kind. Answers the order, the revision
-- and the version to edit next. Refused: an unknown customer (DKI01), an unknown order (DKQ01), another customer, no
-- open draft (DKQ03), a stale draft (DKQ02), an invalid field or header key, a line naming a currency (DKQ06). Restated
-- whole: a third patch of its body would be one too many to read.
-- restates 1240: 16 of 90 lines change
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
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)
  from public, anon;
grant execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb, jsonb)
  to authenticated;

-- ── the state of the order's payment ────────────────────────────────────────────────────────────────────────────────
-- The payment of the order [o], as its invoice stands: `none` while the order has no invoice; else what the match of the
-- invoice that stands paid (a match awaiting approval pays nothing yet) and what is open: nothing once the invoice is
-- paid whole, or what a part payment left was written off; the state is `paid` when nothing is open, `unpaid` when
-- nothing was paid, else `partly`. Read, never stored, so the order follows its invoice: a match undone is a payment
-- undone. It says the state, the invoice and the two amounts, as the invoice list does, and nothing of the payments.
create or replace function public.customer_order_payment(o public.customer_orders)
returns jsonb
language sql stable set search_path = public as $fn$
  select coalesce((
    select jsonb_build_object(
             'state', case when x.open_minor <= 0 then 'paid' when x.paid_minor = 0 then 'unpaid' else 'partly' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', greatest(x.open_minor, 0))
      from (select v.id as invoice_id, p.paid as paid_minor,
                   case when m.status = 'confirmed' and (m.resolution <> 'under_accepted' or m.writeoff_at is not null)
                        then 0 else v.total_cents - p.paid end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
              left join public.invoice_matches m on m.invoice_id = v.id
              -- an overpayment pays the invoice, no more
              cross join lateral (select case when m.status = 'confirmed' then least(m.paid_cents, v.total_cents)::bigint
                                              else 0::bigint end as paid) p
             where i.order_id = o.id) x),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0));
$fn$;
revoke execute on function public.customer_order_payment(public.customer_orders) from public, anon, authenticated;

-- ── the anchored changes: the order's JSON, the order of a quote, the customers, a returning member, the payments ───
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
  -- the order's JSON, and so each row of the list, says the state of its payment
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$    'goods_to_deliver', o.order_type <> 'return'$o$,
    $n$    -- the payment of the order's invoice, read from it: none while there is no invoice
    'payment', public.customer_order_payment(o),
    'goods_to_deliver', o.order_type <> 'return'$n$);
  if v_def is null then raise exception '1246: customer_order_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- an order made from a quote takes what its customer gives a new order, beside the business's currency
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.create_order_from_quote_v1(uuid, uuid)'::regprocedure),
    $o$          jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)))$o$,
    $n$          public.customer_order_header_defaults(p_workspace_id, v_q.subject_member_id)
            || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)))$n$);
  if v_def is null then raise exception '1246: create_order_from_quote_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- each customer of the list says its usual method
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.billing_customers_v1(uuid)'::regprocedure),
    $o$'customer_only', m.status = 'customer',$o$,
    $n$'customer_only', m.status = 'customer',
                                           'payment_method', m.default_payment_method,$n$);
  if v_def is null then raise exception '1246: billing_customers_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a member who returns keeps the usual method they paid by, as they keep their billing identity
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.house_member_return_columns()'::regprocedure),
    $o$"einvoice_endpoint_scheme", "billing_subdivision",$o$,
    $n$"einvoice_endpoint_scheme", "billing_subdivision", "default_payment_method",$n$);
  if v_def is null then raise exception '1246: house_member_return_columns anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a recorded payment's method is a word of the list, or none
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_payment(uuid, uuid, integer, text, text, date, text, uuid[], uuid)'::regprocedure),
    $o$  -- Free-form-but-bounded method tag; the app sends one of the
  -- PaymentMethod enum wire names ('' = not specified, old clients).
$o$,
    $n$  -- The method is a word of the governed list (payment_method_ids, the app's PaymentMethod words); '' or none: not
  -- said (an older app's). The length is checked first, as it always was; the list after a repeated request, which
  -- answers the declaration it made.
$n$);
  if v_def is null then raise exception '1246: record_payment comment anchor is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  -- #3556 — a claim is of one month: the payment's period is theirs.
$o$,
    $n$  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    raise exception 'unknown payment method' using errcode = 'P0001';
  end if;
  -- #3556 — a claim is of one month: the payment's period is theirs.
$n$);
  if v_def is null then raise exception '1246: record_payment list anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- a declared payment of standalone invoices takes the same list
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_standalone_payment_v1(uuid, uuid, integer, text, text, date, uuid[], uuid)'::regprocedure),
    $o$  if v_paid_on > v_today then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'paid_on_future'), 'payment date is in the future');
$o$,
    $n$  -- the method is a word of the governed list, or none, as record_payment's
  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'method_unknown'), 'unknown payment method');
  end if;
  if v_paid_on > v_today then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'paid_on_future'), 'payment date is in the future');
$n$);
  if v_def is null then raise exception '1246: record_standalone_payment_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1246);
