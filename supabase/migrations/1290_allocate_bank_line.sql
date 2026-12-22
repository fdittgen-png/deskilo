-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two commands and two internal helpers are new; the parts of a line answer their customer under one more key. An app
--  of the last release ignores the key and undoes a match as before.)
--
-- A receipt is split over several invoices in one command, and each part is undone alone.
--   * bank_receipt_credits: the receipt and every credit a part of it made, each with whether it awaits an approval.
--   * bank_line_money_in: each part also names its customer.
--   * bank_line_unmatch_part: the undoing of one payment of one invoice, with every check it needs. It is the body
--     unmatch_bank_line_in_v1 ran, which now calls it, so both undoings refuse and record the same.
--   * allocate_bank_line_v1: the parts of a receipt, all or nothing, each with the amount due the person saw.
--   * unallocate_bank_line_v1: what the receipt paid on one invoice is undone; its other parts stand.
-- Both commands keep their request in the store the commands share (request_stored, request_finish): the same request
-- answers its first answer.

-- ── the receipt and the credits made from it ───────────────────────────────

-- Receipt [p_ledger_id] and, step by step, every credit a part of it made. waiting: the match that made the credit, or
-- one before it, still awaits its approval.
create or replace function public.bank_receipt_credits(p_ledger_id uuid)
returns table (ledger_id uuid, waiting boolean) language sql stable set search_path = public as $fn$
  with recursive credits(ledger_id, waiting) as (
    -- union drops a repeated row, so the walk always ends
    select p_ledger_id, false where p_ledger_id is not null
    union
    select p.credit_ledger_id, c.waiting or coalesce(e.status = 'pending', false)
      from credits c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.events e on e.id = p.event_id
     where p.credit_ledger_id is not null
  )
  select c.ledger_id, c.waiting from credits c;
$fn$;
revoke execute on function public.bank_receipt_credits(uuid) from public, anon, authenticated;

-- Where the money of line [l] went: allocations and credit_left_cents. A line without a payment has no part and no
-- credit; for money out both are null, because its payments are listed under payments. Each part names its customer:
-- a part is a customer's, a line is not.
-- restates 1281
create or replace function public.bank_line_money_in(l public.bank_statement_lines)
returns jsonb language sql stable set search_path = public as $fn$
  with credits as (
    select c.ledger_id from public.bank_receipt_credits(case when l.amount_cents > 0 then l.payment_ledger_id end) c
  ), parts as (
    select p.id, p.workspace_id, p.invoice_id, p.matched_at,
           p.amount_cents - coalesce(made.amount_cents, 0) as amount_cents,
           coalesce(e.status = 'pending', false) as pending
      from credits c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.ledger_entries made on made.id = p.credit_ledger_id
      left join public.events e on e.id = p.event_id
  )
  select case when l.amount_cents > 0 then jsonb_build_object(
    'allocations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'invoice_id', i.id, 'number', i.number, 'member_id', i.member_id, 'amount_cents', p.amount_cents,
               -- nothing is owed any more on an invoice voided, replaced by a settlement or written off
               'still_due_cents', case
                  when i.voided_at is not null or i.settled_by_invoice_id is not null
                    or exists (select 1 from public.invoice_matches m
                                where m.invoice_id = i.id and m.writeoff_at is not null) then 0
                  else greatest(public.invoice_still_due_cents(i.id), 0) end,
               'pending', p.pending,
               'day', public.book_local_day(p.workspace_id, p.matched_at))
               order by p.matched_at, p.id)
        from parts p join public.invoices i on i.id = p.invoice_id), '[]'::jsonb),
    'credit_left_cents', coalesce((select sum(public.payment_left_cents(c.ledger_id)) from credits c), 0)::bigint)
  else jsonb_build_object('allocations', null, 'credit_left_cents', null) end;
$fn$;
revoke execute on function public.bank_line_money_in(public.bank_statement_lines) from public, anon, authenticated;

-- ── the undoing of one part ────────────────────────────────────────────────

-- Undoes what payment [p_payment_ledger_id] paid on invoice [p_invoice_id], for line [p_line], which the caller holds
-- locked and whose right it checked. The match becomes what its other payments make it; the money is free again.
create or replace function public.bank_line_unmatch_part(
  p_ws uuid, p_me uuid, p_line public.bank_statement_lines, p_invoice_id uuid, p_payment_ledger_id uuid,
  p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_line public.bank_statement_lines := p_line;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_first uuid;
  v_rest_at timestamptz;
  v_event public.events;
  v_named boolean;
  v_next uuid;
  v_next_by uuid;
  v_next_at timestamptz;
  v_unmatch uuid := gen_random_uuid();
  v_reversal uuid := gen_random_uuid();
begin
  -- The order of the locks is fixed: the line (the caller's), the invoice, its links.
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_ws for update;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id for update;
  select * into v_pay from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = p_payment_ledger_id for update;
  -- The state is read AGAIN under the locks: what was true when the screen
  -- was drawn is not what is decided on.
  if v_invoice.id is null or v_match.invoice_id is null or v_pay.invoice_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;
  select * into v_event from public.events where id = v_pay.event_id;
  if v_match.status is distinct from 'confirmed' or v_event.status is distinct from 'confirmed' then
    raise exception 'this match awaits its validation: reject it there' using errcode = 'DKB01';
  end if;
  if v_pay.resolution = 'over_credit_note' or v_pay.credit_ledger_id is not null
     or v_match.credit_ledger_id is not null or v_match.writeoff_at is not null
     or v_invoice.settled_by_invoice_id is not null
     or exists (select 1 from public.invoices s where s.settled_by_invoice_id = v_invoice.id) then
    raise exception 'this match did more than link a payment: it cannot be undone here' using errcode = 'DKB04';
  end if;
  -- The aggregate must be the sum of its payments: a match whose amount the
  -- payments do not explain is not restated by guesswork.
  if v_match.paid_cents is distinct from
     (select sum(amount_cents) from public.invoice_match_payments where invoice_id = v_invoice.id) then
    raise exception 'the payments of this invoice do not add up to its match' using errcode = 'DKB05';
  end if;
  -- Each payment's booking date, as the matching books it: the invoice's FIRST
  -- payment is booked when it was submitted (its validation changes the
  -- status only), an ADDITIONAL one when it was confirmed (the aggregate
  -- takes the decision's moment). The latest other payment by that date is
  -- what the match is restated from.
  select id into v_first from public.invoice_match_payments
   where invoice_id = v_invoice.id order by matched_at, id limit 1;
  select p.id, case when p.id = v_first then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_invoice.id and p.payment_ledger_id <> p_payment_ledger_id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments where id = v_rest_id;
  -- Two payments submitted in one transaction can share their matched_at (old
  -- rows): which was first cannot be told, so nothing is restated by guesswork.
  if exists (select 1 from public.invoice_match_payments
              where invoice_id = v_invoice.id and id <> v_first
                and matched_at = (select matched_at from public.invoice_match_payments where id = v_first)) then
    raise exception 'the order of the payments of this invoice cannot be told' using errcode = 'DKB05';
  end if;
  -- The first payment goes last: once it is gone, which remaining payment
  -- was additional (booked at its confirmation) would have to be guessed.
  if v_pay.id = v_first and v_rest_id is not null then
    raise exception 'undo the later payments of this invoice first' using errcode = 'DKB07';
  end if;
  -- The payment undone, the match and the date the match would take: none
  -- of them may stand in a closed period of the books.
  if public.book_period_closed(p_ws, public.book_local_day(p_ws,
       coalesce(v_match.writeoff_at,
                case when v_pay.id = v_first then v_pay.matched_at
                     else coalesce(v_event.decided_at, v_pay.matched_at) end)))
     or public.book_period_closed(p_ws, public.book_local_day(p_ws, coalesce(v_match.writeoff_at, v_match.matched_at)))
     or (v_rest.invoice_id is not null and public.book_period_closed(p_ws,
           public.book_local_day(p_ws, coalesce(v_match.writeoff_at, v_rest_at)))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
  end if;

  -- Whether this is the part the line itself names. Who matched any other part, and when, is read from the part.
  v_named := v_line.invoice_id is not distinct from v_invoice.id
             and v_line.payment_ledger_id is not distinct from p_payment_ledger_id;

  -- The record of the reversal first, then the match goes; the credit stays.
  -- The subject is the acting staff member, never the invoice's member (events_select
  -- lets a subject read its events), and the reason is not in the payload: it
  -- stays in bank_line_unmatches, which the invoice's member cannot read.
  insert into public.events
    (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values
    (v_reversal, p_ws, 'invoice_payment_reversed', 'created', p_me, p_me,
     jsonb_build_object(
       'invoice_id', v_invoice.id, 'number', v_invoice.number,
       'line_id', v_line.id, 'payment_ledger_id', p_payment_ledger_id,
       'amount_cents', v_pay.amount_cents, 'resolution', v_pay.resolution,
       'original_event_id', v_pay.event_id, 'unmatch_id', v_unmatch),
     'applied', now());
  insert into public.bank_line_unmatches
    (id, workspace_id, line_id, invoice_id, payment_ledger_id, amount_cents, resolution,
     matched_by_member_id, matched_at, original_event_id, reversal_event_id,
     reason, request_id, actor_member_id)
  values
    (v_unmatch, p_ws, v_line.id, v_invoice.id, p_payment_ledger_id, v_pay.amount_cents,
     v_pay.resolution, case when v_named then v_line.matched_by_member_id else v_event.actor_member_id end,
     case when v_named then v_line.matched_at else v_pay.matched_at end, v_pay.event_id, v_reversal,
     p_reason, p_request_id, p_me);
  delete from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = p_payment_ledger_id;
  -- The last payment of the invoice: the match goes. Otherwise the match is
  -- what the remaining payments make it, as match_invoice builds it:
  -- their sum, and the latest one's link, event, note and date. Less than the
  -- total is a part payment, accepted as such.
  if v_rest.invoice_id is null then
    delete from public.invoice_matches where invoice_id = v_invoice.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_invoice.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), p_reason),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_invoice.id;
  end if;
  -- The line names the latest invoice its own payment still pays, or none. Another part gone changes nothing there.
  if v_named then
    select p.invoice_id, e.actor_member_id, p.matched_at into v_next, v_next_by, v_next_at
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
     where p.payment_ledger_id = p_payment_ledger_id
     order by p.matched_at desc, p.id desc limit 1;
    update public.bank_statement_lines
       set invoice_id = v_next, matched_by_member_id = v_next_by, matched_at = v_next_at
     where id = v_line.id
    returning * into v_line;
  end if;
  return jsonb_build_object('id', v_line.id, 'invoice_id', v_invoice.id,
    'payment_ledger_id', p_payment_ledger_id, 'unmatch_id', v_unmatch,
    'remaining_cents', coalesce((select paid_cents from public.invoice_matches where invoice_id = v_invoice.id), 0),
    'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.bank_line_unmatch_part(uuid, uuid, public.bank_statement_lines, uuid, uuid, text, uuid)
  from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- The undoing of a line's one invoice hands its part to the shared core: its own checks before that stay as they are.
do $patch$
declare
  v_def text := pg_get_functiondef('public.unmatch_bank_line_in_v1(uuid, text, uuid)'::regprocedure);
  -- where the body of one invoice starts; everything from here to the end moved into the core
  v_start constant text := $o$  select * into v_invoice from public.invoices
   where id = v_line.invoice_id and workspace_id = v_ws for update;
$o$;
begin
  if pg_temp.anchor_replace(v_def, v_start, '') is null then
    raise exception 'unmatch_bank_line_in_v1: anchor 1 is not found exactly once' using errcode = 'P0001';
  end if;
  v_def := left(v_def, strpos(v_def, v_start) - 1) || $n$  return public.bank_line_unmatch_part(v_ws, v_me, v_line, v_line.invoice_id, v_line.payment_ledger_id,
    v_reason, p_request_id);
end;
$function$
$n$;
  v_def := pg_temp.anchor_replace(v_def, $o$  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_first uuid;
  v_rest_at timestamptz;
  v_event public.events;
$o$, '');
  if v_def is null then
    raise exception 'unmatch_bank_line_in_v1: anchor 2 is not found exactly once' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$  v_unmatch uuid := gen_random_uuid();
  v_reversal uuid := gen_random_uuid();
$o$, '');
  if v_def is null then
    raise exception 'unmatch_bank_line_in_v1: anchor 3 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) to authenticated;

-- ── the split of a receipt ─────────────────────────────────────────────────

-- Splits what is free of line [p_line_id]'s receipt over [p_allocations], a list of {invoice_id, amount_cents,
-- due_cents}: due_cents is what the person saw as due. All parts or none. What no part takes stays on the receipt.
create or replace function public.allocate_bank_line_v1(p_line_id uuid, p_allocations jsonb, p_note text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_parts jsonb;
  v_digest text;
  v_part record;
  v_invoice public.invoices;
  v_member uuid;
  v_ledger uuid;
  v_due bigint;
  v_total bigint := 0;
  v_note text := btrim(coalesce(p_note, ''));
  v_from uuid[];
  v_free bigint[];
  v_usable bigint;
  v_waiting bigint;
  v_i int := 1;
  v_rest bigint;
  v_take bigint;
  v_last uuid;
  v_answer jsonb;
begin
  -- Authorised first, locked after: an unknown line has no business, and the guard turns that away as it turns away
  -- a caller without the right.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  if jsonb_typeof(p_allocations) is distinct from 'array' then
    raise exception 'the parts are a list' using errcode = 'DKB02';
  end if;
  if jsonb_array_length(p_allocations) = 0 then
    raise exception 'no invoice to pay' using errcode = 'DKB02';
  end if;
  if exists (select 1 from jsonb_array_elements(p_allocations) x
              where coalesce(x ->> 'invoice_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
                 or coalesce(x ->> 'amount_cents', '') !~ '^[1-9][0-9]{0,9}$'
                 or coalesce(x ->> 'due_cents', '') !~ '^-?[0-9]{1,10}$') then
    raise exception 'each part names an invoice, a positive amount and the amount due that was seen' using errcode = 'DKB02';
  end if;
  if (select count(distinct lower(x ->> 'invoice_id')) from jsonb_array_elements(p_allocations) x)
     <> jsonb_array_length(p_allocations) then
    raise exception 'an invoice appears twice' using errcode = 'DKB02';
  end if;
  select jsonb_agg(jsonb_build_object('invoice_id', (x ->> 'invoice_id')::uuid, 'amount_cents', (x ->> 'amount_cents')::bigint,
                                      'due_cents', (x ->> 'due_cents')::bigint) order by n)
    into v_parts from jsonb_array_elements(p_allocations) with ordinality as a(x, n);
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'parts', v_parts, 'note', v_note)::text);

  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered first and changes nothing.
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'allocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice' using errcode = 'DKB02';
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: it settles nothing' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;

  -- The lock order of the matching: the invoices by id, then the payment, then the credits made from it.
  perform 1 from public.invoices
   where workspace_id = v_ws and id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(v_parts) x)
   order by id for update;
  v_ledger := v_line.payment_ledger_id;
  if v_ledger is not null then
    select member_id into v_member from public.ledger_entries where id = v_ledger for update;
    perform 1 from public.ledger_entries
     where id in (select c.ledger_id from public.bank_receipt_credits(v_ledger) c) order by id for update;
  end if;

  -- Every part is judged before anything is written.
  for v_part in
    select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount,
           (x ->> 'due_cents')::bigint as seen
      from jsonb_array_elements(v_parts) with ordinality as a(x, n) order by n
  loop
    select * into v_invoice from public.invoices where id = v_part.invoice_id and workspace_id = v_ws;
    if v_invoice.id is null then
      raise exception 'unknown invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.currency <> v_line.currency then
      raise exception 'the invoice is in another currency than the movement' using errcode = 'DKB02';
    end if;
    -- A receipt not booked yet belongs to the customer of its first part.
    v_member := coalesce(v_member, v_invoice.member_id);
    if v_invoice.member_id is null or v_invoice.member_id <> v_member then
      raise exception 'an invoice is another customer''s' using errcode = 'DKB02';
    end if;
    -- The amount due has one rule, the one the screen read: a figure that moved meanwhile asks for a new review.
    v_due := public.invoice_still_due_cents(v_invoice.id);
    if v_due <> v_part.seen then
      raise exception 'the amount due changed meanwhile' using errcode = 'DK409',
        detail = jsonb_build_object('invoice_id', v_invoice.id, 'seen_cents', v_part.seen, 'due_cents', v_due)::text;
    end if;
    if v_part.amount > v_due then
      raise exception 'a part is more than what is due on its invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.settled_by_invoice_id is not null then
      raise exception 'the invoice is settled by another document' using errcode = 'DKB02';
    end if;
    -- One payment pays an invoice once: the matching would refuse a second part without a code the app can map.
    if exists (select 1 from public.bank_receipt_credits(v_ledger) c
                join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
               where p.invoice_id = v_invoice.id) then
      raise exception 'this receipt already pays this invoice: undo that part first' using errcode = 'DKB02';
    end if;
    v_total := v_total + v_part.amount;
  end loop;

  if v_ledger is null then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
    values
      (v_ws, v_member, 'credit', 'payment', v_line.amount_cents::int,
       left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                     nullif(v_line.remittance, ''), v_line.transaction_id), 200),
       to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date)
    returning id into v_ledger;
    update public.bank_statement_lines
       set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = now()
     where id = p_line_id;
  end if;

  -- What the parts are paid from: the receipt first, then the credits made from it, oldest first.
  select array_agg(s.ledger_id order by s.is_receipt desc, s.created_at, s.ledger_id),
         array_agg(case when s.waiting then 0 else s.free end order by s.is_receipt desc, s.created_at, s.ledger_id),
         coalesce(sum(s.free) filter (where not s.waiting), 0), coalesce(sum(s.free) filter (where s.waiting), 0)
    into v_from, v_free, v_usable, v_waiting
    from (select c.ledger_id, c.waiting, c.ledger_id = v_ledger as is_receipt, le.created_at,
                 greatest(coalesce(public.payment_left_cents(c.ledger_id), 0), 0) as free
            from public.bank_receipt_credits(v_ledger) c join public.ledger_entries le on le.id = c.ledger_id) s;
  if v_total > v_usable then
    if v_total <= v_usable + v_waiting then
      raise exception 'the credit of this movement awaits the validation of its match' using errcode = 'DKB01';
    end if;
    raise exception 'the parts are more than what is left of the receipt' using errcode = 'DKB02';
  end if;

  -- A part below the amount due needs a note: without one the bank's own text says where the money came from.
  v_note := coalesce(nullif(v_note, ''), nullif((select description from public.ledger_entries where id = v_ledger), ''),
                     v_line.value_date::text);
  for v_part in
    select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount
      from jsonb_array_elements(v_parts) with ordinality as a(x, n) order by n
  loop
    v_rest := v_part.amount;
    while v_rest > 0 loop
      while v_free[v_i] = 0 loop v_i := v_i + 1; end loop;
      v_take := least(v_rest, v_free[v_i]);
      perform public.match_invoice(v_part.invoice_id, v_from[v_i],
        case when v_take = public.invoice_still_due_cents(v_part.invoice_id) then 'exact' else 'under_accepted' end,
        v_note, v_take::int);
      v_free[v_i] := v_free[v_i] - v_take;
      v_rest := v_rest - v_take;
      if v_from[v_i] = v_ledger then v_last := v_part.invoice_id; end if;
    end loop;
  end loop;

  -- An app of the last release reads one invoice, the last one the receipt itself pays, and undoes that one. A part paid
  -- from a credit is not that, and a line attached to a declared payment is detached instead: both leave it as it is.
  if v_last is not null
     and not exists (select 1 from public.bank_line_links k
                      where k.line_id = p_line_id and k.kind = 'declared' and k.payment_ledger_id = v_ledger
                        and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    update public.bank_statement_lines
       set invoice_id = v_last, matched_by_member_id = v_me, matched_at = now()
     where id = p_line_id;
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  v_answer := jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_ledger, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'allocate_bank_line_v1', v_digest, v_answer);
end;
$fn$;
revoke execute on function public.allocate_bank_line_v1(uuid, jsonb, text, uuid) from public, anon;
grant execute on function public.allocate_bank_line_v1(uuid, jsonb, text, uuid) to authenticated;

-- ── the undoing of what a receipt paid on one invoice ──────────────────────

-- Undoes everything line [p_line_id]'s receipt, or a credit made from it, paid on invoice [p_invoice_id]; the other
-- parts stand and the money is free again. The customer is the part's, never read from the line.
create or replace function public.unallocate_bank_line_v1(p_line_id uuid, p_invoice_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_digest text;
  v_part record;
  v_member uuid;
  v_n int := 0;
  v_cents bigint := 0;
  v_answer jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'invoice_id', p_invoice_id, 'reason', v_reason)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'unallocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  -- the undoing of a whole line keeps its request id in its own record
  if exists (select 1 from public.bank_line_unmatches where workspace_id = v_ws and request_id = p_request_id) then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
  end if;
  if v_reason = '' then
    raise exception 'state why the part is undone' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  select member_id into v_member from public.invoices where id = p_invoice_id and workspace_id = v_ws for update;
  -- The latest part first: the core lets the first payment of an invoice go last.
  for v_part in
    select p.payment_ledger_id, p.amount_cents, e.payload
      from public.bank_receipt_credits(v_line.payment_ledger_id) c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.events e on e.id = p.event_id
     where p.invoice_id = p_invoice_id and p.workspace_id = v_ws
     order by p.matched_at desc, p.id desc
  loop
    -- A part the customer's own declaration made belongs to that payment: the line is detached from it instead.
    if v_part.payload ? 'claim_source' then
      raise exception 'the customer declared this part: detach the movement instead' using errcode = 'DKB04';
    end if;
    v_n := v_n + 1;
    -- Each payment undone has a record of its own, and a request id stands in one record: a further one takes an id
    -- made from the request and the payment, the same every time.
    perform public.bank_line_unmatch_part(v_ws, v_me, v_line, p_invoice_id, v_part.payment_ledger_id, v_reason,
      case when v_n = 1 then p_request_id else md5(p_request_id::text || v_part.payment_ledger_id::text)::uuid end);
    v_cents := v_cents + v_part.amount_cents;
    select * into v_line from public.bank_statement_lines where id = p_line_id;
  end loop;
  if v_n = 0 then
    raise exception 'this movement does not pay this invoice' using errcode = 'DKB01';
  end if;
  v_answer := jsonb_build_object('id', p_line_id, 'invoice_id', p_invoice_id, 'member_id', v_member,
                                 'amount_cents', v_cents, 'payment_ledger_id', v_line.payment_ledger_id, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'unallocate_bank_line_v1', v_digest, v_answer);
end;
$fn$;
revoke execute on function public.unallocate_bank_line_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.unallocate_bank_line_v1(uuid, uuid, text, uuid) to authenticated;

select public.set_deskilo_schema_version(1290);
