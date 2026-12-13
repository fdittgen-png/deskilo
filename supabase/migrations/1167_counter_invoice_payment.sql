-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two constraints widened, reference rows added, two new functions, one restated; no row changes)
--
-- #4970 -- a payment at the till settles an open invoice (decision of 13 Dec 2026 on #4970). The payment is a counter
-- receipt of its own kind, `payment`: its source is the invoice (`source_kind = 'invoice'`, `source_ref` = its id), it has
-- no lines and moves no stock, and every revenue reader (the day close, the French journal's sales totals, the period
-- close, the German TSE amounts) counts sales only, so it adds no revenue: the invoice carries it. The drawer counts it,
-- because the cash is in the drawer. Each partial payment is its own receipt (owner, 11 Dec: one receipt per payment),
-- and the request id stops a replay. A payment in cash into the drawer of an open session is confirmed at once, as the
-- cashier's decision: the cash is taken, so the invoice shows it paid. Any other tender, a till without sessions, or a
-- cashier paying their own invoice waits for the business's validation, as every payment does.
--
-- A country with a fiscal chain refuses it until its signing is built: Germany (a TSE-signed payment without a VAT split,
-- #5016) and France (a journal entry of type payment outside the sales totals, #5017). A receipt is never left unsigned.
--
-- A reversal writes a receipt of the same kind that corrects the payment, removes the invoice's part and reopens what is
-- due; it adds no revenue, needs the right to pay money out, and lands in an open session (after a day close: the
-- current one, never a closed day).

-- ── 1. the payment kind ──────────────────────────────────────────────────
alter table public.counter_receipts drop constraint counter_receipts_kind_check;
alter table public.counter_receipts add constraint counter_receipts_kind_check
  check (kind in ('sale', 'correction', 'payment'));
-- a correction always names what it corrects; a payment may (its reversal); a sale never does
alter table public.counter_receipts drop constraint counter_receipts_check1;
alter table public.counter_receipts add constraint counter_receipts_corrects_check
  check ((kind <> 'correction' or corrects_receipt_id is not null) and (kind <> 'sale' or corrects_receipt_id is null));
-- one reversal per payment
create unique index counter_receipts_payment_reversed_once on public.counter_receipts (workspace_id, corrects_receipt_id)
  where kind = 'payment' and corrects_receipt_id is not null;

-- ── 2. the operation, per country ────────────────────────────────────────
alter table public.counter_country_operations drop constraint counter_country_operations_operation_check;
alter table public.counter_country_operations add constraint counter_country_operations_operation_check
  check (operation in ('issue_receipt', 'correct_receipt', 'reconcile_tender', 'sign_fiscal', 'export_fiscal', 'settle_invoice'));
-- where a receipt is issued without a fiscal chain, a payment of an invoice is too
insert into public.counter_country_operations
  (country_code, operation, regime, specification, specification_version, effective_from, adapter, evidence, outcome, reason, confirmed)
select o.country_code, 'settle_invoice', o.regime, o.specification, o.specification_version, o.effective_from, o.adapter,
       case when o.outcome = 'supported' then 'pgTAP 761 (a payment at the till settles an invoice and adds no revenue)' else o.evidence end,
       o.outcome, o.reason, false
  from public.counter_country_operations o
 where o.operation = 'issue_receipt' and o.country_code not in ('DE', 'FR');
-- Germany and France: not until the payment is signed (#5016) or journalled (#5017)
insert into public.counter_country_operations
  (country_code, operation, regime, specification, specification_version, effective_from, adapter, evidence, outcome, reason, confirmed)
select o.country_code, 'settle_invoice', o.regime, o.specification, o.specification_version, o.effective_from, null,
       'none: no adapter signs or journals a payment of an invoice yet', 'unavailable',
       'A payment of an invoice at the till is not yet signed or journalled in this country: nothing is taken.', false
  from public.counter_country_operations o
 where o.operation = 'issue_receipt' and o.country_code in ('DE', 'FR');

-- ── 3. confirming a payment part at once ─────────────────────────────────
-- What respond_to_event does when an invoice_payment event is accepted, for the part a till payment just made: the cash
-- is in the drawer, so no validation waits for it. The cashier's acceptance is recorded as the decision.
create or replace function public.counter_invoice_part_confirm(p_event_id uuid, p_member_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_event public.events;
begin
  select * into v_event from public.events e where e.id = p_event_id for update;
  if v_event.status <> 'pending' then return; end if;
  insert into public.event_decisions (event_id, member_id, decision) values (p_event_id, p_member_id, 'accept');
  update public.events set status = 'confirmed', decided_at = now() where id = p_event_id;
  update public.invoice_matches set status = 'confirmed' where event_id = p_event_id;
  if coalesce(v_event.payload ->> 'additional', 'false') = 'true' then
    update public.invoice_matches m
       set paid_cents = m.paid_cents + jr.amount_cents, resolution = jr.resolution,
           note = case when jr.note = '' then m.note else jr.note end, payment_ledger_id = jr.payment_ledger_id,
           matched_at = now(), by_name = jr.by_name
      from public.invoice_match_payments jr
     where jr.event_id = p_event_id and m.invoice_id = jr.invoice_id;
  end if;
end
$fn$;
revoke execute on function public.counter_invoice_part_confirm(uuid, uuid) from public, anon, authenticated;

-- the tenders of a till payment: cash or other, each with its amount, adding up to [p_amount] exactly
create or replace function public.counter_payment_tenders(p_tenders jsonb, p_amount bigint)
returns void language plpgsql immutable set search_path = public as $fn$
declare
  v_t jsonb;
  v_sum bigint := 0;
begin
  if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0 then
    raise exception 'a payment is settled by its tenders' using errcode = 'DKL06', detail = 'tenders_missing';
  end if;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if coalesce(v_t ->> 'kind', '') not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    if coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    if v_t ? 'cash_given_minor' and (v_t ->> 'kind' <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  if v_sum <> p_amount then
    raise exception 'the tenders do not add up to the amount' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
end
$fn$;
revoke execute on function public.counter_payment_tenders(jsonb, bigint) from public, anon, authenticated;

-- the open session a till act lands in (DKL12 otherwise); null where the business runs no till sessions and names none
create or replace function public.counter_payment_session(p_workspace_id uuid, p_session_id uuid)
returns public.counter_till_sessions language plpgsql security definer set search_path = public as $fn$
declare
  v_sess public.counter_till_sessions;
begin
  if p_session_id is null and not public.feature_effective(p_workspace_id, 'counterTillSessions') then
    return v_sess;
  end if;
  -- share-locked: a close (for update) waits for this transaction, and a session closed first refuses the act
  select * into v_sess from public.counter_till_sessions s
   where s.id = p_session_id and s.workspace_id = p_workspace_id for share;
  if v_sess.id is null or v_sess.state <> 'open' then
    raise exception 'open the till first' using errcode = 'DKL12',
      detail = jsonb_build_object('reason', case when v_sess.id is null then 'till_open_first' else 'closed' end, 'till_id', v_sess.till_id)::text;
  end if;
  return v_sess;
end
$fn$;
revoke execute on function public.counter_payment_session(uuid, uuid) from public, anon, authenticated;

-- ── 4. a payment of an invoice at the till ───────────────────────────────
create or replace function public.counter_invoice_payment_v1(
  p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_invoice_id uuid, p_amount_minor bigint, p_tenders jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_actor public.members;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_inv public.invoices;
  v_currency text;
  v_due bigint;
  v_blocker text;
  v_number text;
  v_today date;
  v_ledger uuid;
  v_event uuid;
  v_receipt uuid;
  v_frozen jsonb;
  v_t jsonb;
  v_part int := 0;
  v_left bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_invoice_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKL02', '{"reason": "invoice_payment_shape"}'::jsonb,
      'a payment of an invoice is made with a request id, the invoice and an amount');
  end if;
  v_digest := md5(p_invoice_id::text || '|' || coalesce(p_till_session_id::text, '') || '|' || p_amount_minor::text || '|'
                  || coalesce(p_tenders::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  -- the country first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  -- a journalled business writes no payment receipt the journal would count as a sale (#5017)
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till takes no payment of an invoice yet');
  end if;
  select * into v_inv from public.invoices i where i.id = p_invoice_id for update;
  if v_inv.id is null or v_inv.workspace_id <> p_workspace_id then
    raise exception 'this invoice is not one of this business' using errcode = 'DKL20';
  end if;
  if v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null then
    raise exception 'this invoice is cancelled or settled by another' using errcode = 'DKL21',
      detail = case when v_inv.voided_at is not null then 'voided' else 'settled' end;
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if upper(v_inv.currency) is distinct from v_currency then
    raise exception 'this invoice is in another currency' using errcode = 'DKL22';
  end if;
  v_blocker := public.invoice_match_blocker(p_invoice_id);
  v_due := public.invoice_still_due_cents(p_invoice_id);
  if v_blocker in ('matched', 'nothing_due') or v_due <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKL18';
  end if;
  if p_amount_minor > v_due then
    raise exception 'the amount is more than what is due' using errcode = 'DKL19',
      detail = jsonb_build_object('due_minor', v_due)::text;
  end if;
  perform public.counter_payment_tenders(p_tenders, p_amount_minor);

  -- everything is accepted: now the number, the credit and its part of the invoice
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  v_today := public.workspace_today(p_workspace_id);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on,
                                     allocation_mode)
  values (p_workspace_id, v_inv.member_id, 'credit', 'payment', p_amount_minor::int,
          'Till payment ' || v_number || ' of invoice ' || coalesce(v_inv.number, ''), to_char(v_today, 'YYYY-MM'), v_today,
          'explicit')
  returning id into v_ledger;
  select * into v_actor from public.members m where m.id = v_me and m.user_id = auth.uid();
  perform public.match_invoice_part(v_actor, p_invoice_id, v_ledger,
    case when p_amount_minor = v_due then 'exact' else 'under_accepted' end, 'Till payment ' || v_number, p_amount_minor::int);
  select jr.event_id into v_event from public.invoice_match_payments jr where jr.payment_ledger_id = v_ledger;
  -- cash in the drawer of an open session (counted at its close) is confirmed at once, as the cashier's decision; any
  -- other tender, a till without sessions, or a cashier paying their own invoice waits for the business's validation
  if v_sess.id is not null and v_inv.member_id <> v_me
     and not exists (select 1 from jsonb_array_elements(p_tenders) t where t ->> 'kind' <> 'cash') then
    perform public.counter_invoice_part_confirm(v_event, v_me);
  end if;
  v_left := public.invoice_still_due_cents(p_invoice_id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_currency, 'issued_at', now(), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'settles', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'due_before_minor', v_due::text,
                                  'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'ledger_id', v_ledger,
                                  'event_id', v_event),
    'totals', jsonb_build_object('total_minor', p_amount_minor::text, 'tax_minor', '0'),
    'financial_subject_id', v_inv.member_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id)
  values (p_workspace_id, 'finalized', 'payment', v_currency, v_inv.member_id, 'invoice', v_inv.id::text, v_number,
          v_frozen, p_amount_minor, 0, v_op.id, v_op.regime, v_me, v_me, now(), v_sess.id)
  returning id into v_receipt;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                        recorded_by_member_id, cash_given_minor, change_minor)
    values (p_workspace_id, v_receipt, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, now(), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'currency', v_currency, 'invoice_id', v_inv.id,
    'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'replayed', false));
end
$fn$;
revoke execute on function public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb) from public, anon;
grant execute on function public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb) to authenticated;

-- ── 5. its reversal ──────────────────────────────────────────────────────
create or replace function public.counter_invoice_payment_reverse_v1(
  p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_receipt_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_orig public.counter_receipts;
  v_part public.invoice_match_payments;
  v_event public.events;
  v_rest public.invoice_match_payments;
  v_invoice uuid;
  v_number text;
  v_receipt uuid;
  v_frozen jsonb;
  v_left bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  -- money goes back out of the drawer: whoever records outgoing payments
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to pay money out' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null or btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKL02', '{"reason": "reversal_shape"}'::jsonb, 'a reversal names the payment and why');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_till_session_id::text, '') || '|' || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_orig from public.counter_receipts r where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_orig.id is null or v_orig.state <> 'finalized' or v_orig.kind <> 'payment' or v_orig.corrects_receipt_id is not null
     or exists (select 1 from public.counter_receipts c where c.workspace_id = p_workspace_id and c.corrects_receipt_id = v_orig.id) then
    raise exception 'only a payment not yet reversed is reversed' using errcode = 'DKL04';
  end if;
  -- the current open session: a closed day is never changed
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  -- a journalled business writes no payment receipt the journal would count as a sale (#5017), a reversal neither
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till reverses no payment of an invoice yet');
  end if;

  -- the invoice's part goes, and what is due reopens
  select * into v_part from public.invoice_match_payments jr
   where jr.payment_ledger_id = (v_orig.frozen #>> '{settles,ledger_id}')::uuid;
  v_invoice := (v_orig.frozen #>> '{settles,invoice_id}')::uuid;
  perform 1 from public.invoices i where i.id = v_invoice for update;
  perform 1 from public.invoice_matches m where m.invoice_id = v_invoice for update;
  if v_part.id is not null then
    select * into v_event from public.events e where e.id = v_part.event_id;
    delete from public.invoice_match_payments where id = v_part.id;
    select * into v_rest from public.invoice_match_payments jr where jr.invoice_id = v_invoice order by jr.created_datetime desc limit 1;
    if v_rest.id is null then
      delete from public.invoice_matches where invoice_id = v_invoice;
    else
      update public.invoice_matches m
         set paid_cents = m.paid_cents - case when v_event.status = 'confirmed' then v_part.amount_cents else 0 end,
             resolution = 'under_accepted', event_id = case when m.event_id = v_part.event_id then v_rest.event_id else m.event_id end,
             payment_ledger_id = v_rest.payment_ledger_id, matched_at = now()
       where m.invoice_id = v_invoice;
    end if;
    update public.events set payload = payload || jsonb_build_object('reversed', true) where id = v_part.event_id;
  end if;
  delete from public.ledger_entries where id = (v_orig.frozen #>> '{settles,ledger_id}')::uuid;
  v_left := public.invoice_still_due_cents(v_invoice);

  v_number := public.next_document_number(p_workspace_id, 'receipt');
  v_frozen := (v_orig.frozen - 'settles') || jsonb_build_object(
    'number', v_number, 'issued_at', now(), 'tax_point', public.workspace_today(p_workspace_id), 'reason', btrim(p_reason),
    'reverses', jsonb_build_object('invoice_id', v_invoice, 'paid_minor', v_orig.total_minor::text, 'due_after_minor', v_left::text),
    'corrects', v_orig.id);
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id, corrects_receipt_id)
  values (p_workspace_id, 'finalized', 'payment', v_orig.currency, v_orig.financial_subject_id, 'invoice', v_orig.source_ref, v_number,
          v_frozen, v_orig.total_minor, 0, v_op.id, v_op.regime, v_me, v_me, now(), v_sess.id, v_orig.id)
  returning id into v_receipt;
  -- the money goes back as it came: the same tenders, out of the drawer
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id)
  select p_workspace_id, v_receipt, t.part, t.kind, t.amount_minor, 'accepted', p_request_id, now(), v_me
    from public.counter_tenders t where t.receipt_id = v_orig.id and t.state = 'accepted';
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'invoice_id', v_invoice, 'due_after_minor', v_left::text, 'replayed', false));
end
$fn$;
revoke execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, text) from public, anon;
grant execute on function public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, text) to authenticated;

-- ── 6. the drawer counts the payments ────────────────────────────────────
-- the cash of invoices paid in [p_session_id], less the payments reversed there (a reversal pays it back out)
create or replace function public.counter_session_invoice_cash(p_session_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(case when r.corrects_receipt_id is null then t.amount_minor else -t.amount_minor end), 0)::bigint
    from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
   where r.till_session_id = p_session_id and r.state = 'finalized' and r.kind = 'payment' and t.kind = 'cash' and t.state = 'accepted'
$fn$;
revoke execute on function public.counter_session_invoice_cash(uuid) from public, anon, authenticated;

-- restates 0937: the payments of invoices in the drawer (two lines added)
create or replace function public.counter_session_cash(p_session_id uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object(
    'float_minor', s.float_minor,
    'cash_sales_minor', coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                                   where r.till_session_id = s.id and r.state = 'finalized' and r.kind = 'sale' and t.kind = 'cash' and t.state = 'accepted'), 0),
    'cash_refunds_minor', coalesce((select sum(f.amount_minor) from public.counter_refunds f where f.till_session_id = s.id and f.kind = 'cash'), 0),
    'paid_in_minor', coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_in'), 0),
    'paid_out_minor', coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_out'), 0),
    'offline_refused_cash_minor', coalesce((select sum(o.cash_given_minor - o.change_minor) from public.counter_offline_sales o
                                              where o.till_session_id = s.id and o.state = 'refused'), 0),
    -- #4970: the cash of invoices paid at this till, less the payments reversed here
    'cash_invoice_payments_minor', public.counter_session_invoice_cash(s.id),
    'unresolved_card_minor', coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                                        where r.till_session_id = s.id and t.kind = 'card' and t.state in ('requested', 'unknown')), 0))
         || jsonb_build_object('expected_minor',
              s.float_minor
              + coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                           where r.till_session_id = s.id and r.state = 'finalized' and r.kind = 'sale' and t.kind = 'cash' and t.state = 'accepted'), 0)
              + public.counter_session_invoice_cash(s.id)
              - coalesce((select sum(f.amount_minor) from public.counter_refunds f where f.till_session_id = s.id and f.kind = 'cash'), 0)
              + coalesce((select sum(o.cash_given_minor - o.change_minor) from public.counter_offline_sales o
                           where o.till_session_id = s.id and o.state = 'refused'), 0)
              + coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_in'), 0)
              - coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_out'), 0))
    from public.counter_till_sessions s where s.id = p_session_id
$function$;
revoke execute on function public.counter_session_cash(uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1167);
