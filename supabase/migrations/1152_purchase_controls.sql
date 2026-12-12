-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an app of the last release records receipts and pays as before; it shows a held payable as held without its
-- Release action, and reads the three new refusals as a refusal without their words)
--
-- 1152 (#4968, #4938 point 4) -- three controls of purchasing:
--
--   1. A supplier invoice reference is recorded once per supplier and business. A bill whose reference, ignoring
--      case and surrounding spaces, another bill of the same supplier already holds is refused (DKX09), whatever
--      that bill's state: a cancelled bill, or one a credit note reversed, keeps its reference. A blank reference
--      is not compared. A trigger, not a unique index, so a pair recorded before this file stays readable and
--      editable; a transaction-level lock per supplier and reference serialises two concurrent recordings.
--   2. An approved bill charged against a purchase order whose net amount differs from the goods accepted at the
--      ordered prices (less what earlier approved bills of the order charged) by more than the setting
--      `purchase.variance_tolerance_percent` stands as a HELD payable (hold_reason 'variance', with the amount
--      expected). No payment is recorded on it (DKX10) until a person who approves expenses releases it with a
--      reason (`release_purchase_hold_v1`, DKX11 for a release without its reason, or by the person who captured or
--      sent the bill above `purchase.single_approval_below_units`, the four eyes of decide_purchase_v1). A line
--      captured gross-only counts its gross less its tax in both the bill and the earlier bills, so it errs to a hold.
--   3. A receipt line records the quantity accepted and the quantity rejected with its reason. Rejected goods are
--      not counted as received, so they are not put away into stock (the put-away is bounded by the line's accepted
--      quantity) and the amount a bill is matched against counts only accepted goods. Accepted plus rejected beyond
--      what is left of the order line is refused (DKX12), as a rejection without its reason is.
--
-- The rule of 2 and 3 is the app's lib/features/money/domain/purchase_match.dart (receiptLineProblem,
-- acceptedGoodsCents, expectedPayableCents, varianceHeld): the same checks in the same order, the same rounding.
--
-- record_purchase_order_receipt_v1, decide_purchase_v1 and record_supplier_payment_v1 are patched at asserted
-- anchors; purchase_order_json and purchase_obligation_json are restated whole with their new keys.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('purchase.variance_tolerance_percent', 'int', '2'::jsonb, 0, 100, 'percent', 'billing', array['workspace'], 'manageBilling', null, true, null, 'purchase_variance_hold (#4968)', 'A supplier bill charged against a purchase order is held when its net amount differs from the goods accepted at the ordered prices by more than this percentage. Nothing is paid on a held bill until a person who approves expenses releases it with a reason. 0 holds every difference.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 1. one supplier invoice reference per supplier and business ─────────────
create index if not exists purchase_documents_bill_reference
  on public.purchase_documents (workspace_id, supplier_id, lower(btrim(original_reference)))
  where kind = 'bill';

create or replace function public.purchase_documents_reference_unique()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_ref text := lower(btrim(coalesce(new.original_reference, '')));
  v_other uuid;
begin
  if new.kind <> 'bill' or new.supplier_id is null or v_ref = '' then
    return new;
  end if;
  -- a row that keeps its supplier and reference is not judged again (a pair recorded before 1152 stays editable)
  if tg_op = 'UPDATE' and old.kind = 'bill' and old.supplier_id is not distinct from new.supplier_id
     and lower(btrim(coalesce(old.original_reference, ''))) = v_ref then
    return new;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'purchase_reference:' || new.workspace_id::text || ':' || new.supplier_id::text || ':' || v_ref, 0));
  select d.id into v_other from public.purchase_documents d
   where d.workspace_id = new.workspace_id and d.supplier_id = new.supplier_id and d.kind = 'bill'
     and lower(btrim(d.original_reference)) = v_ref and d.id <> new.id
   limit 1;
  if v_other is not null then
    perform public.refuse('DKX09',
      jsonb_build_object('reference', btrim(new.original_reference), 'purchase_id', v_other),
      'this supplier invoice reference is already recorded for this supplier');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_documents_reference_unique() from public, anon, authenticated;

drop trigger if exists purchase_documents_reference_unique on public.purchase_documents;
create trigger purchase_documents_reference_unique
  before insert or update of original_reference, supplier_id, kind on public.purchase_documents
  for each row execute function public.purchase_documents_reference_unique();

-- ── 3. the rejected quantity of a receipt line ──────────────────────────────
-- audience: all row readers (the order, receipt and payable tables grant select to authenticated whole; their row
-- policies decide who reads a row, and every new column here is read by whoever reads its row)
alter table public.purchase_order_lines
  add column if not exists rejected_quantity numeric not null default 0;
alter table public.purchase_order_lines drop constraint if exists purchase_order_lines_rejected_quantity_check;
alter table public.purchase_order_lines
  add constraint purchase_order_lines_rejected_quantity_check check (rejected_quantity >= 0);

alter table public.purchase_order_receipt_lines
  add column if not exists rejected_quantity numeric not null default 0,
  add column if not exists rejection_reason text not null default '';
alter table public.purchase_order_receipt_lines drop constraint if exists purchase_order_receipt_lines_quantity_check;
alter table public.purchase_order_receipt_lines
  add constraint purchase_order_receipt_lines_quantity_check
  check (quantity >= 0 and rejected_quantity >= 0 and quantity + rejected_quantity > 0);
alter table public.purchase_order_receipt_lines drop constraint if exists purchase_order_receipt_lines_rejection_reason_check;
alter table public.purchase_order_receipt_lines
  add constraint purchase_order_receipt_lines_rejection_reason_check
  check (char_length(rejection_reason) <= 300 and (rejected_quantity = 0 or btrim(rejection_reason) <> ''));

-- What an order's accepted goods come to at the ordered prices (net, in the order's currency).
create or replace function public.purchase_order_expected_cents(p_order_id uuid)
returns bigint
language sql
stable
security definer
set search_path = public
as $fn$
  select coalesce(sum(round(l.received_quantity * l.unit_price_cents)), 0)::bigint
    from public.purchase_order_lines l where l.order_id = p_order_id;
$fn$;
revoke execute on function public.purchase_order_expected_cents(uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.record_purchase_order_receipt_v1(uuid, uuid, integer, date, jsonb, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_complete boolean;
begin$o$, $n$  v_complete boolean;
  v_rejected numeric;
  v_reason text;
begin$n$);
  if v_def is null then
    raise exception '1152: the declarations of record_purchase_order_receipt_v1 are not where expected' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$    v_qty := nullif(e ->> 'quantity', '')::numeric;
    if v_qty is null or v_qty <= 0 then
      raise exception 'a line is received in a quantity above zero' using errcode = '22023';
    end if;
    if v_line.received_quantity + v_qty > v_line.quantity then
      raise exception 'line % would receive more than was ordered', v_line.line_no using errcode = '22023';
    end if;
    insert into public.purchase_order_receipt_lines (workspace_id, receipt_id, order_line_id, quantity)
    values (p_workspace_id, v_receipt, v_line.id, v_qty);
    update public.purchase_order_lines set received_quantity = received_quantity + v_qty
     where id = v_line.id;$o$, $n$    -- #4968: what was accepted, and what was rejected with its reason; only the accepted goods are received
    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 0);
    v_rejected := coalesce(nullif(e ->> 'rejected_quantity', '')::numeric, 0);
    v_reason := left(btrim(coalesce(e ->> 'rejection_reason', '')), 300);
    if v_qty < 0 or v_rejected < 0 or v_qty + v_rejected <= 0 then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'),
        format('line %s is received in a quantity above zero', v_line.line_no));
    end if;
    if v_rejected > 0 and v_reason = '' then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'reason'),
        format('line %s rejects goods without saying why', v_line.line_no));
    end if;
    if v_line.received_quantity + v_line.rejected_quantity + v_qty + v_rejected > v_line.quantity then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_ordered',
          'left', v_line.quantity - v_line.received_quantity - v_line.rejected_quantity),
        format('line %s would receive more than was ordered', v_line.line_no));
    end if;
    insert into public.purchase_order_receipt_lines
      (workspace_id, receipt_id, order_line_id, quantity, rejected_quantity, rejection_reason)
    values (p_workspace_id, v_receipt, v_line.id, v_qty, v_rejected, v_reason);
    update public.purchase_order_lines
       set received_quantity = received_quantity + v_qty, rejected_quantity = rejected_quantity + v_rejected
     where id = v_line.id;$n$);
  if v_def is null then
    raise exception '1152: the line loop of record_purchase_order_receipt_v1 is not where expected' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$  select bool_and(l.received_quantity >= l.quantity) into v_complete$o$,
    $n$  select bool_and(l.received_quantity + l.rejected_quantity >= l.quantity) into v_complete$n$);
  if v_def is null then
    raise exception '1152: the completion of record_purchase_order_receipt_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- An order as the app reads it: each line's rejected quantity, and what its accepted goods come to.
-- restates 0681
CREATE OR REPLACE FUNCTION public.purchase_order_json(p_order uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', o.id, 'reference', o.reference, 'year', o.year, 'number', o.number,
    'supplier_id', o.supplier_id, 'supplier_name', s.name, 'state', o.state,
    'currency', o.currency, 'expected_on', o.expected_on, 'note', o.note,
    'recipient_email', o.recipient_email, 'revision', o.revision,
    'sent_at', o.sent_at, 'sent_via', o.sent_via, 'cancelled_at', o.cancelled_at,
    'cancel_reason', o.cancel_reason, 'created_at', o.created_datetime,
    'accepted_cents', public.purchase_order_expected_cents(o.id),
    'lines', coalesce((select jsonb_agg(jsonb_build_object(
               'line_no', l.line_no, 'service_id', l.service_id, 'description', l.description,
               'quantity', l.quantity, 'unit', l.unit, 'unit_price_cents', l.unit_price_cents,
               'vat_rate_percent', l.vat_rate_percent, 'received_quantity', l.received_quantity,
               'rejected_quantity', l.rejected_quantity)
             order by l.line_no) from public.purchase_order_lines l where l.order_id = o.id), '[]'::jsonb))
    from public.purchase_orders o join public.suppliers s on s.id = o.supplier_id
   where o.id = p_order;
$function$;
revoke execute on function public.purchase_order_json(uuid) from public, anon, authenticated;

-- ── 2. the variance hold and its release ────────────────────────────────────
alter table public.purchase_obligations
  add column if not exists hold_expected_cents bigint,
  add column if not exists release_reason text not null default '',
  add column if not exists released_by_member_id uuid,
  add column if not exists released_at timestamptz;
alter table public.purchase_obligations drop constraint if exists purchase_obligations_release_reason_check;
alter table public.purchase_obligations
  add constraint purchase_obligations_release_reason_check check (char_length(release_reason) <= 300);
alter table public.purchase_obligations drop constraint if exists purchase_obligations_releaser_fkey;
alter table public.purchase_obligations
  add constraint purchase_obligations_releaser_fkey
  foreign key (workspace_id, released_by_member_id) references public.members (workspace_id, id);

-- Holds the payable [p_obligation_id] of an approved supplier bill charged against a purchase order when the
-- bill's net differs from what the order's accepted goods leave to charge by more than the tolerance. Internal:
-- the approval calls it.
create or replace function public.purchase_variance_hold(p_obligation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  o public.purchase_obligations;
  d public.purchase_documents;
  v_order public.purchase_orders;
  v_expected bigint;
  v_billed bigint;
  v_tolerance numeric;
begin
  select * into o from public.purchase_obligations where id = p_obligation_id for update;
  if o.id is null or o.creditor_kind <> 'supplier' or o.state <> 'open' then return; end if;
  select * into d from public.purchase_documents where id = o.purchase_id;
  if d.id is null or d.kind <> 'bill' or d.purchase_order_id is null then return; end if;
  select * into v_order from public.purchase_orders
   where id = d.purchase_order_id and workspace_id = d.workspace_id;
  if v_order.id is null then return; end if;
  -- one approval of the order at a time: two bills approved together against the same received goods are matched
  -- one after the other, so the second counts the first as an earlier approved bill
  perform 1 from public.purchase_orders where id = d.purchase_order_id and workspace_id = d.workspace_id for update;
  -- what the accepted goods leave to charge once the order's earlier approved bills are counted
  v_expected := greatest(public.purchase_order_expected_cents(v_order.id)
    - coalesce((select sum(coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))) from public.purchase_documents b
                  join public.purchase_lines l on l.purchase_id = b.id
                 where b.workspace_id = d.workspace_id and b.purchase_order_id = v_order.id
                   and b.kind = 'bill' and b.state = 'approved' and b.id <> d.id), 0), 0);
  -- a line captured gross-only (net_cents null, 0461) counts its gross less its tax: it is never left out of either sum
  select coalesce(sum(coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))), 0) into v_billed
    from public.purchase_lines l where l.purchase_id = d.id;
  v_tolerance := coalesce((public.setting_value(o.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0);
  if v_order.currency = d.currency and abs(v_billed - v_expected) * 100 <= v_tolerance * v_expected then
    return;
  end if;
  update public.purchase_obligations
     set state = 'held', hold_reason = 'variance', hold_expected_cents = v_expected
   where id = o.id;
end;
$fn$;
revoke execute on function public.purchase_variance_hold(uuid) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.decide_purchase_v1(uuid, uuid, integer, boolean, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    returning id into v_obligation;$o$, $n$    returning id into v_obligation;
    -- #4968: a bill whose amount differs from the goods accepted beyond the tolerance stands held
    perform public.purchase_variance_hold(v_obligation);$n$);
  if v_def is null then
    raise exception '1152: the payable of decide_purchase_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.record_supplier_payment_v1(uuid, uuid, bigint, integer, uuid, date, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  if o.state <> 'open' then$o$, $n$  -- #4968: nothing is paid on a payable held for a variance until it is released
  if o.state = 'held' then
    perform public.refuse('DKX10', jsonb_build_object('obligation_id', o.id, 'hold_reason', o.hold_reason),
      'this payable is held until a person who approves expenses releases it');
  end if;
  if o.state <> 'open' then$n$);
  if v_def is null then
    raise exception '1152: the state check of record_supplier_payment_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- Releases a payable held for a variance: a person who approves expenses, with a reason, at its revision. The same
-- request id with the same entries answers the original.
create or replace function public.release_purchase_hold_v1(
  p_workspace_id uuid, p_obligation_id uuid, p_revision int, p_reason text, p_request_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  o public.purchase_obligations;
  d public.purchase_documents;
  v_result jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'releasing a held payable is not available', 'releasing a held payable is not available');
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'a release has its request id');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKX11', '{"problem": "reason"}'::jsonb, 'state why the held payable is released');
  end if;
  v_digest := md5(v_me::text || p_obligation_id::text || coalesce(p_revision, 0)::text || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'release_hold', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into o from public.purchase_obligations
   where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKX11', '{"problem": "unknown"}'::jsonb, 'unknown payable');
  end if;
  if o.state <> 'held' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not held');
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  -- four eyes, as decide_purchase_v1: the person who captured or sent the bill does not release it, unless its gross
  -- is below purchase.single_approval_below_units
  select * into d from public.purchase_documents where id = o.purchase_id and workspace_id = p_workspace_id;
  if (d.submitter_member_id = v_me or d.submitted_by_member_id = v_me)
     and not ((select coalesce(sum(l.gross_cents), 0) from public.purchase_lines l where l.purchase_id = d.id)
              < coalesce((public.setting_value(p_workspace_id, 'purchase.single_approval_below_units') #>> '{}')::bigint, 0) * 100) then
    perform public.refuse('DKX11', '{"problem": "self"}'::jsonb, 'another person releases a bill you submitted');
  end if;
  update public.purchase_obligations
     set state = 'open', release_reason = left(btrim(p_reason), 300), released_by_member_id = v_me,
         released_at = now(), revision = revision + 1
   where id = o.id;
  select jsonb_build_object('obligation', public.purchase_obligation_json(po)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'release_hold', v_digest, v_result);
end;
$fn$;
revoke execute on function public.release_purchase_hold_v1(uuid, uuid, int, text, uuid) from public, anon;
grant execute on function public.release_purchase_hold_v1(uuid, uuid, int, text, uuid) to authenticated;

-- A payable as the app reads it: why it is held, what was expected, and its release.
-- restates 0470
CREATE OR REPLACE FUNCTION public.purchase_obligation_json(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv jsonb := public.purchase_obligation_invoice(p_ob);
  v_paid bigint;
  v_applied bigint;
begin
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id;
  v_applied := case when v_inv is null then 0 else p_ob.amount_cents - v_paid end;
  return jsonb_build_object(
    'id', p_ob.id, 'purchase_id', p_ob.purchase_id,
    'creditor_kind', p_ob.creditor_kind,
    'creditor_id', coalesce(p_ob.creditor_member_id, p_ob.creditor_supplier_id),
    'amount_cents', p_ob.amount_cents, 'currency', p_ob.currency,
    'due_on', p_ob.due_on, 'state', p_ob.state, 'hold_reason', p_ob.hold_reason,
    'hold_expected_cents', p_ob.hold_expected_cents,
    'release_reason', p_ob.release_reason, 'released_at', p_ob.released_at,
    'revision', p_ob.revision,
    'paid_cents', v_paid,
    'creditor_name', (select s.name from public.suppliers s
                       where s.workspace_id = p_ob.workspace_id and s.id = p_ob.creditor_supplier_id),
    'mine', exists (select 1 from public.members m
                     where m.workspace_id = p_ob.workspace_id and m.id = p_ob.creditor_member_id
                       and m.user_id = auth.uid()),
    'applied_cents', v_applied,
    'remaining_cents', case when p_ob.state = 'cancelled' then 0
                            else p_ob.amount_cents - v_paid - v_applied end,
    'applied_invoice', v_inv,
    'allocations', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'kind', a.kind, 'amount_cents', a.amount_cents,
        'payment_id', a.payment_id, 'original_allocation_id', a.original_allocation_id,
        'paid_on', coalesce(p.reported_paid_on,
                            (a.created_datetime at time zone 'UTC')::date),
        'method', case when a.kind in ('offset', 'credit') then a.kind else p.method end,
        'reference', case a.kind
                       when 'offset' then (select i.number from public.invoices i
                                            where i.id = a.invoice_id)
                       when 'credit' then (select d.original_reference
                                             from public.purchase_documents d
                                            where d.id = a.credit_document_id)
                       else p.reference end,
        'reversed', exists (select 1 from public.purchase_settlement_allocations r
                             where r.original_allocation_id = a.id))
        order by a.created_datetime, a.id)
        from public.purchase_settlement_allocations a
        left join public.outgoing_payments p
          on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id), '[]'::jsonb));
end;
$function$;
revoke execute on function public.purchase_obligation_json(public.purchase_obligations)
  from public, anon, authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1152);
