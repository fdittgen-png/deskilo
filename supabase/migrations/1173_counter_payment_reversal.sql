-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new table, one new function, two small functions restated, one anchored patch; no row changes)
--
-- #5031 -- a payment of an invoice taken at the till (counter_invoice_payment_v1, 1171) is reversed at the till. The
-- ledger is append-only (0212): the payment's credit is never deleted. Decision of 13 Dec 2026 on #5031:
--   * the reversal posts its own ledger entry, a `refund` charge of the same amount (money paid back to the customer,
--     which monthly invoicing never bills: invoice_lines_for bills only service, package and adjustment charges);
--   * the credit and its reversal are linked by counter_payment_reversals (the ledger_reversal_id pattern of 0513), and
--     an `invoice_payment_reversed` event records it, as a bank match undone does (0660);
--   * the reversed credit counts as used whole: it pays no invoice again, is no credit on account and leaves the
--     customer's statement, so the pair is never billed or offered again;
--   * the invoice's part paid by it goes, so what is due reopens;
--   * a receipt of kind `payment` corrects the payment receipt, with the same tenders paid back out of the drawer
--     (counter_session_invoice_cash, 1171, already counts a correcting payment receipt's cash as paid out).
-- Nothing is deleted from the ledger.
--
--   counter_invoice_payment_reverse_v1   recordOutgoingPayments, an open session where the business runs till sessions,
--                                        never a closed period of the books, refused in a journalled business and where
--                                        the country takes no payment of an invoice. Exactly once per request id.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- ── 1. the record of a reversal ─────────────────────────────────────────
create table if not exists public.counter_payment_reversals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  payment_receipt_id uuid not null,
  reversal_receipt_id uuid not null,
  invoice_id uuid not null,
  payment_ledger_id uuid not null,
  ledger_reversal_id uuid not null,
  reversal_event_id uuid not null,
  amount_minor bigint not null check (amount_minor > 0),
  request_id uuid not null,
  actor_member_id uuid not null,
  reversed_at timestamptz not null default now(),
  foreign key (workspace_id, payment_ledger_id) references public.ledger_entries (workspace_id, id),
  foreign key (workspace_id, ledger_reversal_id) references public.ledger_entries (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  foreign key (payment_receipt_id) references public.counter_receipts (id),
  foreign key (reversal_receipt_id) references public.counter_receipts (id),
  foreign key (invoice_id) references public.invoices (id),
  foreign key (reversal_event_id) references public.events (id),
  constraint counter_payment_reversals_once unique (payment_receipt_id),
  constraint counter_payment_reversals_credit_once unique (payment_ledger_id),
  constraint counter_payment_reversals_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('counter_payment_reversals');
create index if not exists counter_payment_reversals_reversal on public.counter_payment_reversals (ledger_reversal_id);

alter table public.counter_payment_reversals enable row level security;
revoke all on public.counter_payment_reversals from public, anon, authenticated;
grant select on public.counter_payment_reversals to authenticated;
drop policy if exists counter_payment_reversals_select on public.counter_payment_reversals;
create policy counter_payment_reversals_select on public.counter_payment_reversals for select to authenticated
  using (workspace_id in (select public.workspaces_permitting(array['issueInvoices', 'viewFinances']))
         and public.feature_effective(workspace_id, 'counterReceipts'));
drop policy if exists mcp_delegated_deny on public.counter_payment_reversals;
create policy mcp_delegated_deny on public.counter_payment_reversals as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());

-- ── 2. a reversed credit is used whole ──────────────────────────────────
-- restates 0717's payment_used_cents (its snapshot): what the invoices took of a credit, or all of it once the till reversed it
create or replace function public.payment_used_cents(p_ledger uuid)
 returns bigint
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select case
           when exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = p_ledger)
             then (select le.amount_cents from public.ledger_entries le where le.id = p_ledger)::bigint
           else (select coalesce(sum(amount_cents), 0)::bigint
                   from public.invoice_match_payments where payment_ledger_id = p_ledger)
         end;
$function$;

-- restates 0690's refuse_match_of_moved_credit (its snapshot): a credit reversed at the till pays no invoice either
create or replace function public.refuse_match_of_moved_credit()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  perform 1 from public.ledger_entries
   where id in (new.payment_ledger_id, new.credit_ledger_id)
   order by id for update;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id in (new.payment_ledger_id, new.credit_ledger_id)
                 or m.reversal_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this credit was moved: it cannot pay an invoice' using errcode = '22023';
  end if;
  if exists (select 1 from public.counter_payment_reversals r
              where r.payment_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this payment was reversed: it cannot pay an invoice' using errcode = '22023';
  end if;
  return new;
end;
$function$;

-- the customer's statement leaves a reversed credit out from its reversal on, as it does a moved one
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.customer_statement_items(uuid, uuid, timestamp with time zone)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    E'and cm.created_datetime < p_cutoff)',
    E'and cm.created_datetime < p_cutoff)\n         and not exists (select 1 from public.counter_payment_reversals pr\n                          where pr.payment_ledger_id = le.id and pr.reversed_at < p_cutoff)');
  if v_new is null then
    raise exception '1173: customer_statement_items credits anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- ── 3. reversing a payment at the till ──────────────────────────────────
create or replace function public.counter_invoice_payment_reverse_v1(
  p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_receipt_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_pay_rcpt public.counter_receipts;
  v_ledger public.ledger_entries;
  v_inv public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_rest_at timestamptz;
  v_first uuid;
  v_event public.events;
  v_number text;
  v_today date;
  v_reversal_ledger uuid;
  v_reversal_event uuid := gen_random_uuid();
  v_receipt uuid;
  v_frozen jsonb;
  v_amount bigint;
  v_left bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null then
    perform public.refuse('DKL02', '{"reason": "payment_reversal_shape"}'::jsonb,
      'a reversal of a payment is made with a request id and the payment''s receipt');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_till_session_id::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the country first, then the journal, then the drawer: the order of the payment itself (1171)
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till reverses no payment of an invoice yet');
  end if;
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);

  -- the payment receipt, then its invoice, its match and its part: the lock order of 0660
  select * into v_pay_rcpt from public.counter_receipts r
   where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_pay_rcpt.id is null or v_pay_rcpt.kind <> 'payment' or v_pay_rcpt.state <> 'finalized'
     or v_pay_rcpt.corrects_receipt_id is not null or v_pay_rcpt.source_kind <> 'invoice' then
    raise exception 'this receipt is not a payment of an invoice' using errcode = 'DKL23', detail = 'not_payment';
  end if;
  if exists (select 1 from public.counter_payment_reversals x where x.payment_receipt_id = v_pay_rcpt.id) then
    raise exception 'this payment is already reversed' using errcode = 'DKL23', detail = 'reversed';
  end if;
  select * into v_ledger from public.ledger_entries le
   where le.id = (v_pay_rcpt.frozen #>> '{settles,ledger_id}')::uuid and le.workspace_id = p_workspace_id for update;
  select * into v_inv from public.invoices i
   where i.id = v_pay_rcpt.source_ref::uuid and i.workspace_id = p_workspace_id for update;
  select * into v_match from public.invoice_matches m where m.invoice_id = v_inv.id for update;
  select * into v_pay from public.invoice_match_payments p
   where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id for update;
  if v_ledger.id is null or v_inv.id is null or v_match.invoice_id is null or v_pay.invoice_id is null then
    raise exception 'this payment no longer settles its invoice' using errcode = 'DKL23', detail = 'unlinked';
  end if;
  select * into v_event from public.events e where e.id = v_pay.event_id;
  if v_match.status is distinct from 'confirmed' or v_event.status is distinct from 'confirmed' then
    raise exception 'this payment awaits its validation: reject it there' using errcode = 'DKL23', detail = 'pending';
  end if;
  if v_pay.resolution = 'over_credit_note' or v_pay.credit_ledger_id is not null
     or v_match.credit_ledger_id is not null or v_match.writeoff_at is not null
     or v_inv.settled_by_invoice_id is not null then
    raise exception 'this payment did more than pay its invoice' using errcode = 'DKL23', detail = 'more_than_payment';
  end if;
  if v_match.paid_cents is distinct from
     (select sum(p.amount_cents) from public.invoice_match_payments p where p.invoice_id = v_inv.id) then
    raise exception 'the payments of this invoice do not add up to its match' using errcode = 'DKL23', detail = 'match_sum';
  end if;
  -- the latest other payment, by its booking date (0101, as 0660 reads it), is what the match is restated from; the
  -- invoice's first payment goes last
  select p.id into v_first from public.invoice_match_payments p where p.invoice_id = v_inv.id order by p.matched_at, p.id limit 1;
  select p.id, case when p.id = v_first then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_inv.id and p.payment_ledger_id <> v_ledger.id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments p where p.id = v_rest_id;
  if v_pay.id = v_first and v_rest_id is not null then
    raise exception 'reverse the later payments of this invoice first' using errcode = 'DKL23', detail = 'later_payments';
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if public.book_period_closed(p_workspace_id, v_today)
     or public.book_period_closed(p_workspace_id, v_ledger.occurred_on)
     or public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_match.matched_at))
     or (v_rest.invoice_id is not null and public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_rest_at))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKL23', detail = 'period_closed';
  end if;

  -- everything is accepted: the number, the offsetting entry, the record, then the part goes
  v_amount := v_pay_rcpt.total_minor;
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (p_workspace_id, v_ledger.member_id, 'charge', 'refund', v_ledger.amount_cents,
          'Till reversal ' || v_number || ' of payment ' || v_pay_rcpt.number, to_char(v_today, 'YYYY-MM'), v_today)
  returning id into v_reversal_ledger;
  -- the subject is the acting staff member (events_select lets a subject read its events), as 0660 records it
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (v_reversal_event, p_workspace_id, 'invoice_payment_reversed', 'created', v_me, v_me,
          jsonb_build_object('invoice_id', v_inv.id, 'number', v_inv.number, 'payment_ledger_id', v_ledger.id,
                             'ledger_reversal_id', v_reversal_ledger, 'amount_cents', v_pay.amount_cents,
                             'resolution', v_pay.resolution, 'original_event_id', v_pay.event_id,
                             'receipt_id', v_pay_rcpt.id),
          'applied', now());
  delete from public.invoice_match_payments p where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id;
  if v_rest.invoice_id is null then
    delete from public.invoice_matches m where m.invoice_id = v_inv.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_inv.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), 'Till reversal ' || v_number),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_inv.id;
  end if;
  v_left := public.invoice_still_due_cents(v_inv.id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_pay_rcpt.currency, 'issued_at', now(), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'reverses', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'paid_minor', v_amount::text,
                                   'due_after_minor', v_left::text, 'ledger_id', v_ledger.id,
                                   'ledger_reversal_id', v_reversal_ledger, 'event_id', v_reversal_event),
    'totals', jsonb_build_object('total_minor', v_amount::text, 'tax_minor', '0'),
    'financial_subject_id', v_pay_rcpt.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', jsonb_build_object('receipt_id', v_pay_rcpt.id, 'number', v_pay_rcpt.number));
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id, corrects_receipt_id)
  values (p_workspace_id, 'finalized', 'payment', v_pay_rcpt.currency, v_pay_rcpt.financial_subject_id, 'invoice', v_inv.id::text,
          v_number, v_frozen, v_amount, 0, v_op.id, v_op.regime, v_me, v_me, now(), v_sess.id, v_pay_rcpt.id)
  returning id into v_receipt;
  -- the same tenders, paid back
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                      recorded_by_member_id)
  select p_workspace_id, v_receipt, t.part, t.kind, t.amount_minor, 'accepted', p_request_id, now(), v_me
    from public.counter_tenders t where t.receipt_id = v_pay_rcpt.id and t.state = 'accepted' order by t.part;
  insert into public.counter_payment_reversals (workspace_id, payment_receipt_id, reversal_receipt_id, invoice_id,
                                                payment_ledger_id, ledger_reversal_id, reversal_event_id, amount_minor,
                                                request_id, actor_member_id)
  values (p_workspace_id, v_pay_rcpt.id, v_receipt, v_inv.id, v_ledger.id, v_reversal_ledger, v_reversal_event, v_amount,
          p_request_id, v_me);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'corrects_receipt_id', v_pay_rcpt.id, 'invoice_id', v_inv.id,
    'reversed_minor', v_amount::text, 'due_after_minor', v_left::text, 'replayed', false));
end
$fn$;
revoke execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1173);
