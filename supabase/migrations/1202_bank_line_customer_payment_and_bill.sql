-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two append-only tables; three commands; one trigger on ledger_credit_moves; customer_statement_items restated whole
--  with its parameters unchanged;
--  refuse_match_of_moved_credit, payment_used_cents, unmatch_bank_line_in_v1 and bank_statement_lines_v1 patched at
--  anchors; bank_statements_v1 restated whole; no new line state)
--
-- #5136 checkpoint 4a -- two more ends of a bank line, and their undo (rows L3 and L5 of "What a line can become").
--
--   L3  money in becomes a customer's payment with no invoice yet (take_bank_line_payment_v1): a payment credit as
--       match_bank_line_v1 makes, on the member the person names, and no match. Its allocation mode is 'explicit'
--       (0901): only an assignment spends it, never the derivation of a month's bill. The line reads 'recorded'
--       (bank_line_status, unchanged) and the payment waits in /invoices "To do", where one payment already settles
--       one invoice or several (apply_payment_to_invoices). Right: issueInvoices, as L1. Exactly once: a request id
--       is required and kept (bank_line_customer_payments); the same request answers what it answered.
--   L3 undo  unmatch_bank_line_in_v1 now also takes back a line that names no invoice: its credit, still assigned to
--       no invoice, is reversed by a correcting refund charge of the same amount on the same member (as a till
--       reversal's payment is), kept on record with the reason (bank_line_payment_reversals); from then on it counts
--       as used whole (payment_used_cents), is never matched (refuse_match_of_moved_credit) or moved
--       (ledger_credit_moves_refuse_taken_back), and leaves the customer's statement (customer_statement_items); the line is open
--       again. A credit assigned to an invoice or moved since is refused (DKB04: undo that first); a credit dated in
--       a closed period of the books is refused (DKB06).
--       This also ends the 'recorded' line an undone match leaves behind.
--   L5  money out pays an approved supplier's bill (pay_bill_from_bank_line_v1): record_supplier_payment_v1 (the
--       request id of the payment, the line's value day as the day paid, a bank transfer, the line's reference) and
--       reconcile_bank_line_out_v1, in one transaction; both are called, neither is changed. Right:
--       recordOutgoingPayments, as L4. The same request answers what it answered.
--   L5 undo  two ways, as the 16 Dec comment on #5136 asks: unreconcile_bank_line_out_v1 (unchanged) unlinks the bank
--       line and leaves the bill paid by a payment reported as made; reverse_bank_line_bill_payment_v1 unlinks it AND
--       reverses that payment of the bill (reverse_purchase_allocation_v1, called), so the bill is open again.
--
-- The reader of a statement's lines names what each end needs: for a 'recorded' line with no invoice, the member
-- whose payment it is; for an open movement out, the open bills of the line's currency it could pay (supplier,
-- reference, due day, what remains, whether the supplier's current IBAN is the line's) for the person who may pay
-- them; for a reconciled movement out, whether its payment pays a bill. Decision 7 of #5136: a line whose money is
-- identified as a customer's ('recorded') is the business of /invoices "To do" and leaves the bank's count
-- (bank_statements_v1 counts 'open' and 'review'); the app's own count and the Books tile change in the same pull
-- request.
--
-- An app of the last release reads the same columns and calls the same functions with the same parameters; it reads
-- a recorded line as before, does not offer the new ends, and shows a statement's count without its recorded lines.
--
-- Refusals of the new commands: 42501 (a stranger, a member without the right, an assistant's token: the bank's
-- actor check), DKN01 (an unknown line), 0A000 (bankImport off), DKB02 (no request id, no reason, an unknown or
-- departed member, the wrong kind of line or target, another currency), DKG30 (a request id used for another
-- request), DKB01 (decided meanwhile), DKB04 (the payment is assigned to an invoice or moved), DKB06 (a closed period
-- of the books); the undo of a match keeps its own codes (0660); record_supplier_payment_v1 and
-- reverse_purchase_allocation_v1 refuse with their own words.

-- ── the records ─────────────────────────────────────────────────────────────
create table public.bank_line_customer_payments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  payment_ledger_id uuid not null references public.ledger_entries(id),
  member_id uuid not null,
  amount_cents int not null check (amount_cents > 0),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_customer_payments_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_customer_payments');
select public.ensure_table_guards('public.bank_line_customer_payments', array['viewFinances', 'issueInvoices'], null);
create index bank_line_customer_payments_line on public.bank_line_customer_payments (line_id);

create table public.bank_line_payment_reversals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  payment_ledger_id uuid not null references public.ledger_entries(id),
  reversal_ledger_id uuid not null references public.ledger_entries(id),
  member_id uuid not null,
  amount_cents int not null check (amount_cents > 0),
  reason text not null check (char_length(reason) between 1 and 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_payment_reversals_once unique (payment_ledger_id),
  constraint bank_line_payment_reversals_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_payment_reversals');
select public.ensure_table_guards('public.bank_line_payment_reversals', array['viewFinances', 'issueInvoices'], null);
create index bank_line_payment_reversals_line on public.bank_line_payment_reversals (line_id);
create index bank_line_payment_reversals_reversal on public.bank_line_payment_reversals (reversal_ledger_id);

-- the patches below replace text at asserted anchors
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── a reversed credit pays nothing ──────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.refuse_match_of_moved_credit()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    raise exception 'this payment was reversed: it cannot pay an invoice' using errcode = 'DKL23', detail = 'reversed';
  end if;
$o$,
    $n$    raise exception 'this payment was reversed: it cannot pay an invoice' using errcode = 'DKL23', detail = 'reversed';
  end if;
  -- #5136 L3: a bank payment taken back is no customer's money any more.
  if exists (select 1 from public.bank_line_payment_reversals r
              where r.payment_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)
                 or r.reversal_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this payment was taken back from its bank movement: it cannot pay an invoice' using errcode = 'DKB01';
  end if;
$n$);
  if v_def is null then raise exception 'refuse_match_of_moved_credit: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.refuse_match_of_moved_credit() from public, anon, authenticated;

-- ── a taken-back payment is spent nowhere ───────────────────────────────────
-- It counts as used whole (as a till reversal's payment does), is never moved, and leaves the customer's statement.

do $patch$
declare
  v_def text := pg_get_functiondef('public.payment_used_cents(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$           when exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = p_ledger)
$o$,
    $n$           when exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = p_ledger)
             or exists (select 1 from public.bank_line_payment_reversals b where b.payment_ledger_id = p_ledger)
$n$);
  if v_def is null then raise exception 'payment_used_cents: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- a taken-back payment is moved to no one: refused where a move is recorded, whatever records it
create or replace function public.refuse_move_of_taken_back_credit()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if exists (select 1 from public.bank_line_payment_reversals b
              where b.payment_ledger_id = new.from_credit_id or b.reversal_ledger_id = new.from_credit_id) then
    raise exception 'this payment was taken back from its bank movement' using errcode = 'DKB01';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.refuse_move_of_taken_back_credit() from public, anon, authenticated;
create trigger ledger_credit_moves_refuse_taken_back before insert on public.ledger_credit_moves
  for each row execute function public.refuse_move_of_taken_back_credit();

-- restates 0751: 2 of 85 lines change
CREATE OR REPLACE FUNCTION public.customer_statement_items(p_workspace_id uuid, p_member_id uuid, p_cutoff timestamp with time zone)
 RETURNS TABLE(currency text, kind text, item_id uuid, amount_cents bigint, sort_at timestamp with time zone, sort_key text, line jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    with docs as (
      select i.id, i.number, i.currency, i.issued_at, i.total_cents,
             (select mt.due_on from public.invoice_maturities mt where mt.invoice_id = i.id) as due_on,
             (i.voided_at is not null and i.voided_at < p_cutoff)
             or exists (select 1 from public.invoices s
                         where s.id = i.settled_by_invoice_id and s.issued_at < p_cutoff) as closed
        from public.invoices i
       where i.workspace_id = p_workspace_id and i.member_id = p_member_id
         and i.issued_at < p_cutoff and i.total_cents <> 0
    ),
    -- The parts allocated by the cutoff, and whether each awaits approval.
    parts as (
      select p.invoice_id, p.payment_ledger_id, p.amount_cents, p.matched_at,
             coalesce(public.invoice_match_event_status_at(p.event_id, p_cutoff) = 'pending', false) as waiting
        from public.invoice_member_match_payments_at(p_workspace_id, p_member_id, p_cutoff) p
    ),
    due as (
      select d.*,
             case
               when d.closed then 0
               when m.id is null then d.total_cents
               when m.status = 'pending' then d.total_cents
               when m.resolution = 'under_accepted'
                    and (m.writeoff_at is null or m.writeoff_at >= p_cutoff)
                 then d.total_cents - coalesce((select sum(pt.amount_cents) from parts pt
                                                 where pt.invoice_id = d.id and not pt.waiting), 0)
               else 0
             end as still_due,
             case
               when d.total_cents < 0 then 'credit_note'
               when m.id is not null and m.status = 'pending'
                 then 'awaiting_approval'
               when m.id is not null then 'partly_paid'
               else 'open'
             end as state
        from docs d
        left join public.invoice_member_matches_at(p_workspace_id, p_member_id, p_cutoff) m on m.invoice_id = d.id
    ),
    credits as (
      select le.id, le.category, le.description, le.occurred_on, le.created_at,
             le.amount_cents - coalesce((select sum(pt.amount_cents) from parts pt
                                          where pt.payment_ledger_id = le.id), 0) as left_cents
        from public.ledger_entries le
       where le.workspace_id = p_workspace_id and le.member_id = p_member_id
         and le.kind = 'credit' and le.category in ('payment', 'adjustment')
         and le.created_at < p_cutoff
         and not exists (select 1 from public.ledger_credit_moves cm
                          where (cm.from_credit_id = le.id or cm.reversal_ledger_id = le.id)
                            and cm.created_datetime < p_cutoff)
         and not exists (select 1 from public.counter_payment_reversals pr
                          where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)
         and not exists (select 1 from public.bank_line_payment_reversals br
                          where br.payment_ledger_id = le.id and br.created_datetime < p_cutoff)
         and not exists (select 1 from public.invoices i
                          where le.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = p_member_id
                            and i.period = le.period and i.issued_at > le.created_at
                            and i.issued_at < p_cutoff
                            and (i.voided_at is null or i.voided_at >= p_cutoff))
    )
  select d.currency, 'invoice', d.id, d.still_due::bigint, d.issued_at, d.number,
         jsonb_build_object(
           'invoice_id', d.id, 'number', d.number, 'issued_at', d.issued_at,
           'due_on', d.due_on, 'total_cents', d.total_cents,
           'still_due_cents', d.still_due, 'state', d.state,
           'allocations', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'payment_id', pt.payment_ledger_id, 'on', pt.matched_at,
                      'amount_cents', pt.amount_cents, 'awaiting_approval', pt.waiting)
                      order by pt.matched_at, pt.payment_ledger_id)
               from parts pt where pt.invoice_id = d.id), '[]'::jsonb))
    from due d where d.still_due <> 0
  union all
  select w.currency_code, 'credit', c.id, -c.left_cents::bigint, c.created_at, c.id::text,
         jsonb_build_object(
           'ledger_id', c.id, 'category', c.category, 'description', c.description,
           'on', coalesce(c.occurred_on, c.created_at::date), 'left_cents', c.left_cents)
    from credits c, public.workspaces w
   where w.id = p_workspace_id and c.left_cents > 0;
$function$;
revoke execute on function public.customer_statement_items(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ── L3: a customer's payment with no invoice yet ────────────────────────────
create or replace function public.take_bank_line_payment_v1(p_line_id uuid, p_member_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_customer_payments;
  v_member public.members;
  v_ledger uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_customer_payments
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.member_id is distinct from p_member_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_done.payment_ledger_id,
      'member_id', v_done.member_id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out is no customer''s payment' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is not null then
    raise exception 'this movement is already a payment' using errcode = 'DKB01';
  end if;
  -- A member's account is kept in the business's currency: a movement in another one is no payment on it.
  if v_line.currency is distinct from (select w.currency_code from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;
  select * into v_member from public.members where id = p_member_id and workspace_id = v_ws;
  if v_member.id is null or v_member.status = 'exited' then
    raise exception 'unknown or departed member' using errcode = 'DKB02';
  end if;
  -- The credit match_bank_line_v1 makes, without the match.
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values
    (v_ws, p_member_id, 'credit', 'payment', v_line.amount_cents::int,
     left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                   nullif(v_line.remittance, ''), v_line.transaction_id), 200),
     to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date, 'explicit')
  returning id into v_ledger;
  update public.bank_statement_lines
     set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  insert into public.bank_line_customer_payments
    (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, request_id, actor_member_id)
  values (v_ws, p_line_id, v_ledger, p_member_id, v_line.amount_cents::int, p_request_id, v_me);
  return jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_ledger, 'member_id', p_member_id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.take_bank_line_payment_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.take_bank_line_payment_v1(uuid, uuid, uuid) to authenticated;

-- ── the undo of money in: a match (0650), or a payment with no invoice (L3) ─
do $patch$
declare
  v_def text := pg_get_functiondef('public.unmatch_bank_line_in_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_done public.bank_line_unmatches;
$o$,
    $n$  v_done public.bank_line_unmatches;
  v_taken public.bank_line_payment_reversals;
  v_credit public.ledger_entries;
  v_day date;
  v_back uuid;
  v_taken_id uuid;
$n$);
  if v_def is null then raise exception 'unmatch_bank_line_in_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'status', public.bank_line_status(v_line));
  end if;
$o$,
    $n$      'status', public.bank_line_status(v_line));
  end if;
  select * into v_taken from public.bank_line_payment_reversals
   where workspace_id = v_ws and request_id = p_request_id;
  if v_taken.id is not null then
    if v_taken.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', null,
      'payment_ledger_id', v_taken.payment_ledger_id, 'reversal_id', v_taken.id,
      'status', public.bank_line_status(v_line));
  end if;
$n$);
  if v_def is null then raise exception 'unmatch_bank_line_in_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  end if;
  if v_line.payment_ledger_id is null or v_line.invoice_id is null then
$o$,
    $n$  end if;
  if v_line.payment_ledger_id is null then
$n$);
  if v_def is null then raise exception 'unmatch_bank_line_in_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_line.payment_ledger_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;
$o$,
    $n$  if v_line.payment_ledger_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;

  -- #5136 L3: a customer's payment taken from the line (take_bank_line_payment_v1) is taken back. Nothing assigned it
  -- to an invoice or moved it since; a correcting refund charge of the same amount on the same member reverses its
  -- credit, as a till reversal's does, and the credit counts as used whole (payment_used_cents); the line is open
  -- again. The reason stays in the record, which the member cannot read. A line a match left (0660) is not this.
  if v_line.invoice_id is null
     and exists (select 1 from public.bank_line_customer_payments c
                  where c.line_id = v_line.id and c.payment_ledger_id = v_line.payment_ledger_id) then
    select * into v_credit from public.ledger_entries where id = v_line.payment_ledger_id for update;
    if exists (select 1 from public.invoice_match_payments p
                where p.payment_ledger_id = v_credit.id or p.credit_ledger_id = v_credit.id)
       or exists (select 1 from public.invoice_matches m
                   where m.payment_ledger_id = v_credit.id or m.credit_ledger_id = v_credit.id) then
      raise exception 'this payment is assigned to an invoice: undo that assignment first' using errcode = 'DKB04';
    end if;
    if exists (select 1 from public.ledger_credit_moves m
                where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
      raise exception 'this payment was moved to another customer: move it back first' using errcode = 'DKB04';
    end if;
    v_day := coalesce(v_credit.occurred_on, public.book_local_day(v_ws, v_credit.created_at));
    if public.book_period_closed(v_ws, v_day) then
      raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
    end if;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
    values (v_ws, v_credit.member_id, 'charge', 'refund', v_credit.amount_cents,
            left('Correction of a payment recorded from the bank: ' || coalesce(v_credit.description, ''), 200),
            v_credit.period, v_day, v_credit.allocation_mode)
    returning id into v_back;
    insert into public.bank_line_payment_reversals
      (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason, request_id,
       actor_member_id)
    values (v_ws, v_line.id, v_credit.id, v_back, v_credit.member_id, v_credit.amount_cents, v_reason, p_request_id,
            v_me)
    returning id into v_taken_id;
    update public.bank_statement_lines
       set payment_ledger_id = null, matched_by_member_id = null, matched_at = null
     where id = v_line.id
    returning * into v_line;
    return jsonb_build_object('id', v_line.id, 'invoice_id', null, 'payment_ledger_id', v_credit.id,
      'reversal_id', v_taken_id, 'status', public.bank_line_status(v_line));
  end if;

$n$);
  if v_def is null then raise exception 'unmatch_bank_line_in_v1: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) to authenticated;

-- ── L5: money out pays an approved supplier's bill ──────────────────────────
create or replace function public.pay_bill_from_bank_line_v1(
  p_line_id uuid, p_obligation_id uuid, p_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.outgoing_payments;
  v_ob public.purchase_obligations;
  v_paid jsonb;
  v_payment uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered: the payment it reported is the one the line names.
  select * into v_done from public.outgoing_payments
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_line.outgoing_payment_id is distinct from v_done.id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_done.id, 'replayed', true,
      'status', public.bank_line_status(v_line));
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays no bill' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is not null then
    raise exception 'this movement already reconciles a payment' using errcode = 'DKB01';
  end if;
  select * into v_ob from public.purchase_obligations
   where id = p_obligation_id and workspace_id = v_ws;
  if v_ob.id is null or v_ob.creditor_kind <> 'supplier' then
    raise exception 'unknown bill' using errcode = 'DKB02';
  end if;
  if v_ob.currency <> v_line.currency then
    raise exception 'the bill is in another currency than the movement' using errcode = 'DKB02';
  end if;
  -- Reported and reconciled in one act: the payment's request id, the bank's value day as the day paid.
  v_paid := public.record_supplier_payment_v1(v_ws, p_obligation_id, -v_line.amount_cents, p_revision,
    p_request_id, v_line.value_date, 'bank_transfer',
    left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                  nullif(v_line.remittance, ''), v_line.transaction_id), 200));
  v_payment := (v_paid ->> 'payment_id')::uuid;
  perform public.reconcile_bank_line_out_v1(p_line_id, v_payment);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_payment, 'replayed', false,
    'obligation', v_paid -> 'obligation', 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, int, uuid) to authenticated;

-- ── L5 undo, the bill too: unlinked and its payment reversed ────────────────
create or replace function public.reverse_bank_line_bill_payment_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_unreconciliations;
  v_alloc public.purchase_settlement_allocations;
  v_ob public.purchase_obligations;
  v_unlinked jsonb;
  v_reversed jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unreconciliations
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_done.outgoing_payment_id,
      'unreconciliation_id', v_done.id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why the payment is undone' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  select a.* into v_alloc from public.purchase_settlement_allocations a
    join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
   where a.workspace_id = v_ws and a.payment_id = v_line.outgoing_payment_id and a.kind = 'payment'
     and o.creditor_kind = 'supplier'
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id);
  if v_alloc.id is null then
    raise exception 'this payment pays no bill: undo the reconciliation alone' using errcode = 'DKB02';
  end if;
  select * into v_ob from public.purchase_obligations where id = v_alloc.obligation_id;
  -- The bank line first (the payment is reported again), then the payment of the bill is reversed: both called.
  v_unlinked := public.unreconcile_bank_line_out_v1(p_line_id, p_reason, p_request_id);
  v_reversed := public.reverse_purchase_allocation_v1(v_ws, v_alloc.id, v_ob.revision, p_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_alloc.payment_id,
    'unreconciliation_id', v_unlinked ->> 'unreconciliation_id', 'allocation_id', v_reversed ->> 'allocation_id',
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.reverse_bank_line_bill_payment_v1(uuid, text, uuid) from public, anon;
grant execute on function public.reverse_bank_line_bill_payment_v1(uuid, text, uuid) to authenticated;

-- ── decision 7: the bank counts the money nobody has identified ─────────────
-- restates 0621
create or replace function public.bank_statements_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.bank_import_actor(p_workspace_id, 'read');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', s.id, 'format', s.format, 'account', s.account, 'currency', s.currency,
      'statement_ref', s.statement_ref, 'file_name', s.file_name,
      'source_sha256', s.source_sha256,
      'period_from', s.period_from, 'period_to', s.period_to,
      'opening_cents', s.opening_cents, 'closing_cents', s.closing_cents,
      'imported_at', s.imported_at,
      'lines', (select count(*) from public.bank_statement_lines l where l.statement_id = s.id),
      -- #5136 decision 7: a customer's payment with no invoice ('recorded') waits in /invoices "To do".
      'open', (select count(*) from public.bank_statement_lines l
                where l.statement_id = s.id
                  and public.bank_line_status(l) in ('open', 'review')))
      order by s.period_to desc, s.imported_at desc)
      from public.bank_statements s where s.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.bank_statements_v1(uuid) from public, anon;
grant execute on function public.bank_statements_v1(uuid) to authenticated;

-- ── the lines, with what each new end needs ─────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_sees_payments boolean;
$o$,
    $n$  v_sees_payments boolean;
  v_pays_bills boolean;
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$    or public.has_permission(v_ws, 'recordOutgoingPayments');
$o$,
    $n$    or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L5: the bills a movement out could pay, for the person who may pay them.
  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
$o$,
    $n$      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
      -- #5136 L3: whose payment a line that names no invoice is.
      'payment_member_id', case when l.invoice_id is null then
          (select c.member_id from public.bank_line_customer_payments c
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      'payment_member_name', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), '')
             from public.bank_line_customer_payments c join public.members m on m.id = c.member_id
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      -- #5136 L5: whether the payment a movement out reconciles pays a supplier's bill.
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$                      and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
$o$,
    $n$                      and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = -l.amount_cents desc, b.due_on nulls last, b.id)
             from (select o.id, o.revision, o.due_on, o.amount_cents,
                          coalesce(su.name, '') as supplier,
                          coalesce(pd.original_reference, '') as reference,
                          o.amount_cents - coalesce((select sum(a.amount_cents)
                                                       from public.purchase_settlement_allocations a
                                                      where a.workspace_id = o.workspace_id
                                                        and a.obligation_id = o.id), 0) as remaining_cents,
                          coalesce((select br.iban <> '' and br.iban = l.counterparty_iban
                                      from public.supplier_bank_revisions br
                                     where br.supplier_id = su.id and br.revision = su.bank_revision), false)
                            as iban_matches
                     from public.purchase_obligations o
                     join public.suppliers su on su.workspace_id = o.workspace_id and su.id = o.creditor_supplier_id
                     left join public.purchase_documents pd on pd.workspace_id = o.workspace_id and pd.id = o.purchase_id
                    where o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier'
                      and o.state = 'open' and o.currency = l.currency) b
            where b.remaining_cents >= -l.amount_cents), '[]'::jsonb)
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1202);
