-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two tables, five new functions for apps, further fields in two answers; functions that read or decide a movement of the bank patched)
-- An app of the last release reads a movement that carries a deposit of the till as matched; its undoing is refused with a sentence.
--
-- The money the till moved is matched.
--   * match_bank_line_till_deposit_v1 takes from a movement in the smaller of what is left of it and of the money a closed
--     session brought to the bank; unmatch_bank_line_till_deposit_v1 gives it back by a second row.
--   * The books carry it on the value day: bank against money in transit. The entry of the till's day does not change.
--   * A bill paid from the drawer is settled in the same act where the person and the bill allow it; otherwise the paid-out
--     is recorded as before and waits in till_bills_waiting_v1, to be settled or linked to a payment recorded by hand.
--   * The payment of such a bill is credited to money in transit, where the till's day put it, and never to the bank.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = 1
              then replace(p_def, p_old, p_new) end;
$$;

-- ── money brought to the bank ───────────────────────────────────────────────
-- The key of a movement with its business, so that a match can never name another business's.
alter table public.bank_statement_lines add constraint bank_statement_lines_of_workspace unique (workspace_id, id);
-- One row is money of a session that arrived with a movement; a taking-back is a row of its own with the sign turned.
create table public.till_deposit_matches (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  session_id uuid not null,
  line_id uuid not null,
  amount_cents bigint not null check (amount_cents <> 0),
  received_on date not null,
  original_match_id uuid,
  reason text not null default '' check (char_length(reason) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint till_deposit_matches_once unique (original_match_id),
  foreign key (workspace_id, session_id) references public.counter_till_sessions (workspace_id, id) on delete cascade,
  foreign key (workspace_id, line_id) references public.bank_statement_lines (workspace_id, id) on delete cascade,
  foreign key (workspace_id, original_match_id) references public.till_deposit_matches (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((original_match_id is null) = (amount_cents > 0)),
  check ((original_match_id is null) = (reason = ''))
);
select public.ensure_system_columns('till_deposit_matches');
select public.ensure_table_guards('public.till_deposit_matches', array['viewFinances', 'issueInvoices', 'recordOutgoingPayments'], null);
create index till_deposit_matches_session on public.till_deposit_matches (session_id);
create index till_deposit_matches_line on public.till_deposit_matches (line_id);

-- ── bills paid from the drawer ──────────────────────────────────────────────
-- Which payment of a bill the money of a paid-out made. A payment that was reversed frees the paid-out again.
create table public.till_bill_payments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  cash_entry_id uuid not null,
  outgoing_payment_id uuid not null,
  -- true: the payment was recorded by hand before and only named here
  by_hand boolean not null,
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint till_bill_payments_once unique (outgoing_payment_id),
  foreign key (workspace_id, cash_entry_id) references public.counter_cash_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, outgoing_payment_id) references public.outgoing_payments (workspace_id, id) on delete cascade,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('till_bill_payments');
select public.ensure_table_guards('public.till_bill_payments', array['viewFinances', 'managePurchases', 'recordOutgoingPayments'], null);
create index till_bill_payments_entry on public.till_bill_payments (cash_entry_id);
create index counter_cash_entries_bill on public.counter_cash_entries (workspace_id) where purchase_document_id is not null;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('till_deposit_matches', null),
('till_bill_payments', null);
-- END EXPORT TABLE ROWS

-- Neither table is edited: a match is taken back by a row, a payment is reversed.
create function public.till_match_never_edited() returns trigger
language plpgsql security definer set search_path = public as $fn$
begin
  raise exception 'a match of the till''s money is never edited, it is taken back' using errcode = 'DKD01';
end;
$fn$;
create trigger till_deposit_matches_kept before update on public.till_deposit_matches
  for each row execute function public.till_match_never_edited();
create trigger till_bill_payments_kept before update on public.till_bill_payments
  for each row execute function public.till_match_never_edited();

-- How much of a movement in is money brought from the till; 0 for every other movement.
create function public.bank_line_deposited_cents(p_line_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(m.amount_cents), 0)::bigint from public.till_deposit_matches m where m.line_id = p_line_id;
$fn$;

-- What is left of the money a session brought to the bank.
create function public.till_deposit_left(p_session_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select coalesce(s.banked_minor, 0) - coalesce((select sum(m.amount_cents) from public.till_deposit_matches m where m.session_id = s.id), 0)::bigint
    from public.counter_till_sessions s where s.id = p_session_id;
$fn$;

-- The money brought to the bank that no movement answers yet: only of days that are final and stand in the books.
create function public.till_deposits_open(p_workspace_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('session_id', s.id, 'till', t.name, 'day', c.business_date, 'left_cents', x.left_cents)
                            order by c.business_date, t.name collate "C", s.id), '[]'::jsonb)
    from public.counter_till_sessions s
    join public.counter_tills t on t.workspace_id = s.workspace_id and t.id = s.till_id
    join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
    cross join lateral (select public.till_deposit_left(s.id) as left_cents) x
   where s.workspace_id = p_workspace_id and s.banked_minor > 0 and x.left_cents > 0
     and not public.till_day_left_out(p_workspace_id, c.business_date);
$fn$;

-- The till's money on a movement: the deposits it carries, and for one that is open those it could answer. One is
-- suggested when it alone has the amount that is left and its day is not after the value day.
create function public.bank_line_till_money(l public.bank_statement_lines, p_open jsonb, p_matches boolean) returns jsonb
language sql stable security definer set search_path = public as $fn$
  with line as (
    select public.bank_line_left_cents(l) as left_cents,
           p_matches and p_open <> '[]'::jsonb and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_status(l) = 'open' and public.bank_line_refunded_cents(l.id) = 0
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  ), offered as (
    select d.*, line.left_cents as line_left, d.left_cents = line.left_cents as same,
           count(*) filter (where d.left_cents = line.left_cents) over () as twins
      from line, jsonb_to_recordset(p_open) as d(session_id uuid, till text, day date, left_cents bigint) where line.open
  )
  select jsonb_build_object(
    'till_deposits', coalesce((
        select jsonb_agg(jsonb_build_object('match_id', m.id, 'session_id', s.id, 'till', t.name, 'day', c.business_date, 'amount_cents', m.amount_cents)
                         order by c.business_date, m.id)
          from public.till_deposit_matches m
          join public.counter_till_sessions s on s.id = m.session_id
          join public.counter_tills t on t.id = s.till_id
          join public.counter_day_closes c on c.id = s.day_close_id
         where m.line_id = l.id and m.original_match_id is null
           and not exists (select 1 from public.till_deposit_matches b where b.original_match_id = m.id)), '[]'::jsonb),
    'till_deposit_candidates', coalesce((
        select jsonb_agg(jsonb_build_object('session_id', o.session_id, 'till', o.till, 'day', o.day, 'left_cents', o.left_cents,
                         'amount_cents', least(o.left_cents, o.line_left), 'suggested', o.same and o.twins = 1 and o.day <= l.value_date)
                         order by o.same desc, o.day desc, o.till collate "C", o.session_id)
          from offered o), '[]'::jsonb));
$fn$;

-- What both commands answer: the movement as it stands now.
create function public.bank_line_till_answer(p_line_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l), 'left_cents', public.bank_line_left_cents(l), 'replayed', false)
         || public.bank_line_till_money(l, '[]'::jsonb, false)
    from public.bank_statement_lines l where l.id = p_line_id;
$fn$;

-- Matches a movement in to money the till brought to the bank: the smaller of what is left of the two.
create function public.match_bank_line_till_deposit_v1(p_line_id uuid, p_session_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  s public.counter_till_sessions;
  v_day date;
  v_digest text;
  v_done jsonb;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || coalesce(p_session_id::text, ''));
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_till_deposit', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no money brought to the bank');
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "supplier_refund"}'::jsonb, 'this movement carries the refund of a supplier: undo that first');
  end if;
  if v_line.state <> 'open' or v_line.payment_ledger_id is not null or public.bank_line_status(v_line) <> 'open' then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'this movement is not open');
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_tills"}'::jsonb, 'the movement is in another currency than the till');
  end if;
  -- Two movements for one deposit at once are measured one after the other.
  select * into s from public.counter_till_sessions where id = p_session_id and workspace_id = v_ws for update;
  if s.id is null then
    perform public.refuse('DKB02', '{"field": "session", "reason": "unknown"}'::jsonb, 'unknown session of a till');
  end if;
  if s.day_close_id is null then
    perform public.refuse('DKB02', '{"field": "session", "reason": "day_not_closed"}'::jsonb,
      'the day of this till is not closed yet, so the amount brought to the bank is not final: close the day first');
  end if;
  select c.business_date into v_day from public.counter_day_closes c where c.id = s.day_close_id;
  if public.till_day_left_out(v_ws, v_day) then
    perform public.refuse('DKB02', '{"field": "session", "reason": "day_not_in_books"}'::jsonb,
      'this day of the till lies in a closed period that was filed without the till: reopen the period first, or book the movement another way');
  end if;
  v_left := public.till_deposit_left(s.id);
  if v_left <= 0 then
    perform public.refuse('DKB02', '{"field": "session", "reason": "nothing_left"}'::jsonb, 'nothing is left of this money brought to the bank');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'deposit'),
      'this movement is dated inside a closed period of the books');
  end if;

  insert into public.till_deposit_matches (workspace_id, session_id, line_id, amount_cents, received_on, request_id, actor_member_id)
  values (v_ws, s.id, v_line.id, least(v_left, public.bank_line_left_cents(v_line)), v_line.value_date, p_request_id, v_me);
  return public.purchase_request_end(v_ws, p_request_id, 'match_till_deposit', v_digest, public.bank_line_till_answer(v_line.id));
end;
$fn$;

-- Takes back all money of the till a movement carries, with the reason: the deposits wait again and the movement is open.
create function public.unmatch_bank_line_till_deposit_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  v_ids uuid[];
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_till_deposit', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  v_ids := array(select m.id from public.till_deposit_matches m
                  where m.line_id = v_line.id and m.original_match_id is null
                    and not exists (select 1 from public.till_deposit_matches b where b.original_match_id = m.id));
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_deposit"}'::jsonb, 'this movement carries no money brought from the till');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'deposit'),
      'this movement is dated inside a closed period of the books');
  end if;
  insert into public.till_deposit_matches (workspace_id, session_id, line_id, amount_cents, received_on, original_match_id, reason, request_id, actor_member_id)
  select m.workspace_id, m.session_id, m.line_id, -m.amount_cents, m.received_on, m.id, v_reason, p_request_id, v_me
    from public.till_deposit_matches m where m.id = any (v_ids) order by m.session_id, m.id;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_till_deposit', v_digest, public.bank_line_till_answer(v_line.id));
end;
$fn$;

-- ── the bill a paid-out names ───────────────────────────────────────────────
-- Whether a payment was made with money of the drawer: then no movement of the bank answers it.
create function public.outgoing_payment_from_till(p_payment_id uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.till_bill_payments b where b.outgoing_payment_id = p_payment_id);
$fn$;

-- What of a paid-out no standing payment of its bill accounts for yet.
create function public.till_bill_left(e public.counter_cash_entries) returns bigint
language sql stable security definer set search_path = public as $fn$
  select case when e.purchase_document_id is null then 0 else e.amount_minor - coalesce((
           select sum(p.amount_cents) from public.till_bill_payments b join public.outgoing_payments p on p.id = b.outgoing_payment_id
            where b.cash_entry_id = e.id and p.state <> 'reversed'), 0)::bigint end;
$fn$;

-- The day the money left the drawer, in the time of the business: the day the entry of the till bears.
create function public.till_bill_day(e public.counter_cash_entries) returns date
language sql stable security definer set search_path = public as $fn$
  select (e.created_datetime at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date from public.workspaces w where w.id = e.workspace_id;
$fn$;

-- Why this person cannot settle the bill of a paid-out now; null when nothing is known against it.
create function public.till_bill_block(e public.counter_cash_entries, p_member_id uuid) returns text
language plpgsql stable security definer set search_path = public as $fn$
declare
  o public.purchase_obligations;
begin
  if not public.has_permission(e.workspace_id, 'recordOutgoingPayments') then return 'not_allowed'; end if;
  select * into o from public.purchase_obligations x where x.workspace_id = e.workspace_id and x.purchase_id = e.purchase_document_id;
  if o.id is null then return 'not_approved'; end if;
  if o.state = 'held' then return 'held'; end if;
  if o.state <> 'open' then return 'not_open'; end if;
  if o.currency <> (select w.currency_code from public.workspaces w where w.id = e.workspace_id) then return 'currency'; end if;
  if (public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint <= 0 then return 'paid'; end if;
  if o.creditor_kind = 'member' and o.creditor_member_id = p_member_id
     and public.may_decide_own(e.workspace_id, 'recordOutgoingPayments', p_member_id,
           public.purchase_amount_functional(o.purchase_id, o.amount_cents, p_member_id)) is null then
    return 'other_person';
  end if;
  if o.creditor_kind = 'supplier' and public.purchase_needs_other_payer(o, p_member_id)
     and exists (select 1 from public.purchase_documents d where d.id = o.purchase_id and d.decided_by_member_id = p_member_id)
     and public.may_decide_own(e.workspace_id, 'recordOutgoingPayments', p_member_id) is null then
    return 'other_person';
  end if;
  if public.book_period_closed(e.workspace_id, public.till_bill_day(e)) then return 'period_closed'; end if;
  return null;
end;
$fn$;

-- Records the payment of the bill a paid-out names, by the command that pays suppliers or the one that pays members back,
-- with every rule of it. The caller holds the row of the entry.
create function public.till_bill_settle(e public.counter_cash_entries, p_member_id uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  o public.purchase_obligations;
  v_amount bigint;
  v_paid jsonb;
begin
  select * into o from public.purchase_obligations x where x.workspace_id = e.workspace_id and x.purchase_id = e.purchase_document_id for update;
  v_amount := least(public.till_bill_left(e), (public.purchase_obligation_json(o) ->> 'remaining_cents')::bigint);
  if o.creditor_kind = 'member' then
    v_paid := public.record_member_reimbursement_v1(e.workspace_id, o.id, v_amount, o.revision, md5(p_request_id::text || ':bill')::uuid,
                                                    public.till_bill_day(e), 'cash', '');
  else
    v_paid := public.record_supplier_payment_v1(e.workspace_id, o.id, v_amount, o.revision, md5(p_request_id::text || ':bill')::uuid,
                                                public.till_bill_day(e), 'cash', '');
  end if;
  insert into public.till_bill_payments (workspace_id, cash_entry_id, outgoing_payment_id, by_hand, request_id, actor_member_id)
  values (e.workspace_id, e.id, (v_paid ->> 'payment_id')::uuid, false, p_request_id, p_member_id);
  return jsonb_build_object('settled', true, 'amount_cents', v_amount, 'left_cents', public.till_bill_left(e), 'payment_id', v_paid -> 'payment_id');
end;
$fn$;

-- Settles the bill while the money is taken out. Whatever speaks against it, the paid-out stands: the money has left the
-- drawer. The answer says which it was.
create function public.till_bill_settle_at_drawer(e public.counter_cash_entries, p_member_id uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_block text := public.till_bill_block(e, p_member_id);
begin
  if v_block is not null then return jsonb_build_object('settled', false, 'reason', v_block); end if;
  begin
    return public.till_bill_settle(e, p_member_id, p_request_id);
  -- only the refusals of the two commands: a fault of the server is not one and goes up
  exception when raise_exception or insufficient_privilege or feature_not_supported or sqlstate 'DKN01' or sqlstate 'DKG11'
      or sqlstate 'DKD01' or sqlstate 'DKX10' or sqlstate 'DKX11' or sqlstate 'DK409' then
    return jsonb_build_object('settled', false, 'reason', 'refused');
  end;
end;
$fn$;

-- The person who acts on a waiting paid-out, and the entry itself, locked.
create function public.till_bill_entry(p_cash_entry_id uuid, p_request_id uuid) returns public.counter_cash_entries
language plpgsql security definer set search_path = public as $fn$
declare
  e public.counter_cash_entries;
begin
  select * into e from public.counter_cash_entries where id = p_cash_entry_id;
  if e.id is null then
    perform public.refuse('DKN01', null, 'you may not record outgoing payments');
  end if;
  perform public.command_actor(e.workspace_id, 'recordOutgoingPayments', 'purchases',
    'you may not record outgoing payments', 'purchases are switched off in this space');
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into e from public.counter_cash_entries where id = p_cash_entry_id for update;
  if e.purchase_document_id is null then
    perform public.refuse('DKG11', '{"field": "cash_entry", "reason": "no_bill"}'::jsonb, 'this paid-out names no bill');
  end if;
  return e;
end;
$fn$;

-- Records what was paid from the drawer as the payment of its bill, on the day the money left.
create function public.till_bill_settle_v1(p_cash_entry_id uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  e public.counter_cash_entries := public.till_bill_entry(p_cash_entry_id, p_request_id);
  v_me uuid;
  v_done jsonb;
  v_digest text;
  v_block text;
begin
  select m.id into v_me from public.members m where m.workspace_id = e.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_digest := md5(v_me::text || e.id::text);
  v_done := public.purchase_request_begin(e.workspace_id, p_request_id, 'till_bill_settle', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  if public.till_bill_left(e) <= 0 then
    perform public.refuse('DKD01', '{"reason": "already_recorded"}'::jsonb, 'this paid-out is already recorded for its bill');
  end if;
  v_block := public.till_bill_block(e, v_me);
  if v_block is not null then
    perform public.refuse(case v_block when 'period_closed' then 'DKB08' when 'held' then 'DKX10' else 'DKG11' end, jsonb_build_object('reason', v_block),
      case v_block
        when 'not_approved' then 'this bill is not approved yet: have it approved first'
        when 'held' then 'this payable is held until a person who approves expenses releases it'
        when 'currency' then 'the bill is in another currency than the till: record its payment by hand'
        when 'paid' then 'nothing remains of this bill: link the payment that was recorded, or reverse it first'
        when 'other_person' then 'another person must record this payment'
        when 'period_closed' then 'the money left the drawer in a closed period of the books: reopen the period first'
        else 'this bill is not open' end);
  end if;
  return public.purchase_request_end(e.workspace_id, p_request_id, 'till_bill_settle', v_digest,
    public.till_bill_settle(e, v_me, p_request_id) || '{"replayed": false}'::jsonb);
end;
$fn$;

-- The payments of the bill of a paid-out that were recorded by hand in cash, of the amount that waits, and that nothing
-- else answers: no movement of the bank and no other paid-out.
create function public.till_bill_hand_payments(e public.counter_cash_entries) returns setof public.outgoing_payments
language sql stable security definer set search_path = public as $fn$
  select p.* from public.purchase_obligations o
    join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id and a.kind = 'payment'
    join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
   where o.workspace_id = e.workspace_id and o.purchase_id = e.purchase_document_id
     and p.method = 'cash' and p.state = 'reported' and p.amount_cents = public.till_bill_left(e)
     and p.currency = (select w.currency_code from public.workspaces w where w.id = e.workspace_id)
     and not public.outgoing_payment_from_till(p.id);
$fn$;

-- Says that a payment recorded by hand is the money of this paid-out, so that it is not recorded twice.
create function public.till_bill_link_v1(p_cash_entry_id uuid, p_payment_id uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  e public.counter_cash_entries := public.till_bill_entry(p_cash_entry_id, p_request_id);
  p public.outgoing_payments;
  v_me uuid;
  v_done jsonb;
  v_digest text;
begin
  select m.id into v_me from public.members m where m.workspace_id = e.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_digest := md5(v_me::text || e.id::text || coalesce(p_payment_id::text, ''));
  v_done := public.purchase_request_begin(e.workspace_id, p_request_id, 'till_bill_link', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;
  -- the row a reconciliation with the bank locks too
  perform 1 from public.outgoing_payments x where x.id = p_payment_id and x.workspace_id = e.workspace_id for update;
  select * into p from public.till_bill_hand_payments(e) x where x.id = p_payment_id;
  if p.id is null then
    perform public.refuse('DKG11', '{"field": "payment", "reason": "not_this_money"}'::jsonb,
      'only a payment of this bill in cash, of the same amount and not matched yet, can be the money of this paid-out');
  end if;
  -- the entry of the payment moves from the bank to money in transit
  if public.book_period_closed(e.workspace_id, p.reported_paid_on) then
    perform public.refuse('DKB08', jsonb_build_object('day', p.reported_paid_on, 'what', 'payment'),
      'this payment is dated inside a closed period of the books: reopen the period first');
  end if;
  insert into public.till_bill_payments (workspace_id, cash_entry_id, outgoing_payment_id, by_hand, request_id, actor_member_id)
  values (e.workspace_id, e.id, p.id, true, p_request_id, v_me);
  return public.purchase_request_end(e.workspace_id, p_request_id, 'till_bill_link', v_digest,
    jsonb_build_object('settled', true, 'amount_cents', p.amount_cents, 'left_cents', public.till_bill_left(e), 'payment_id', p.id, 'replayed', false));
end;
$fn$;

-- The bills paid from the drawer whose payment is not recorded yet, for people who record payments.
create function public.till_bills_waiting_v1(p_workspace_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments' using errcode = 'DKN01';
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.feature_effective(p_workspace_id, 'purchases') then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('entry_id', k.id, 'day', public.till_bill_day(k), 'amount_cents', k.amount_minor, 'left_cents', public.till_bill_left(k),
             'currency', w.currency_code, 'purchase_id', d.id, 'reference', d.original_reference, 'supplier', coalesce(su.name, ''),
             'block', public.till_bill_block(k, v_me),
             'payments', coalesce((select jsonb_agg(jsonb_build_object('payment_id', p.id, 'paid_on', p.reported_paid_on, 'amount_cents', p.amount_cents)
                                                    order by p.reported_paid_on, p.id) from public.till_bill_hand_payments(k) p), '[]'::jsonb))
             order by k.created_datetime, k.id)
      from public.counter_cash_entries k
      join public.workspaces w on w.id = k.workspace_id
      join public.purchase_documents d on d.workspace_id = k.workspace_id and d.id = k.purchase_document_id
      left join public.suppliers su on su.workspace_id = d.workspace_id and su.id = d.supplier_id
     where k.workspace_id = p_workspace_id and k.purchase_document_id is not null and public.till_bill_left(k) > 0), '[]'::jsonb);
end;
$fn$;

-- ── what the books and the check of a period take off money in transit ──────
-- Money brought to the bank that arrived and bills whose payment is recorded, up to a day: what of the till's money in
-- transit is no longer open. Only of days that stand in the books themselves.
create function public.till_transit_matched(p_workspace_id uuid, p_issuer_site_id uuid, p_unassigned boolean, p_to date)
returns table (qualifier text, amount bigint)
language sql stable security definer set search_path = public as $fn$
  select 'cash_deposit', m.amount_cents
    from public.till_deposit_matches m
    join public.counter_till_sessions s on s.id = m.session_id
    join public.counter_tills t on t.id = s.till_id
    join public.counter_day_closes c on c.id = s.day_close_id
   where m.workspace_id = p_workspace_id and m.received_on <= p_to and not public.till_day_left_out(p_workspace_id, c.business_date)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
  union all
  select 'supplier_bill', p.amount_cents
    from public.till_bill_payments b
    join public.outgoing_payments p on p.id = b.outgoing_payment_id and p.state <> 'reversed'
    join public.counter_cash_entries k on k.id = b.cash_entry_id
    join public.counter_till_sessions s on s.id = k.session_id
    join public.counter_tills t on t.id = s.till_id
   where b.workspace_id = p_workspace_id and p.reported_paid_on <= p_to and s.day_close_id is not null
     and not public.till_day_left_out(p_workspace_id, public.till_bill_day(k))
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned));
$fn$;

-- The entries of the money that arrived at the bank and of its taking-back: bank against money in transit.
create function public.till_deposit_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date, p_currency text, p_unassigned boolean)
returns table (day date, loose boolean, entry jsonb)
language sql stable security definer set search_path = public as $fn$
  select m.received_on, t.site_id is null,
         (public.posting_entry('bank', 'till_deposit', m.received_on, m.id, c.number, p_currency,
            public.posting_line(p_issuer_site_id, 'bank', null, m.received_on, m.amount_cents, true)
            || public.posting_line(p_issuer_site_id, 'clearing', 'cash_deposit', m.received_on, m.amount_cents, false)) -> 0)
         || jsonb_build_object('value_date', m.received_on)
         || case when bl.reference <> '' then jsonb_build_object('bank_reference', bl.reference) else '{}'::jsonb end
    from public.till_deposit_matches m
    join public.bank_statement_lines bl on bl.id = m.line_id
    join public.counter_till_sessions s on s.id = m.session_id
    join public.counter_tills t on t.id = s.till_id
    join public.counter_day_closes c on c.id = s.day_close_id
   where m.workspace_id = p_workspace_id and m.received_on between p_from and p_to
     and not public.till_day_left_out(p_workspace_id, c.business_date)
     and (t.site_id = p_issuer_site_id or (t.site_id is null and p_unassigned))
   order by m.received_on, m.created_datetime, m.original_match_id is not null, c.number collate "C", m.id;
$fn$;

-- ── the functions that read it ──────────────────────────────────────────────
do $patch$
declare
  r record;
  v_new text;
  v_carries constant text := $b$  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
$b$;
  v_refund constant text := '  if public.bank_line_refunded_cents(v_line.id) > 0 then';
begin
  for r in select * from (values
    ('bank_line_left_cents', '- public.bank_line_refunded_cents(l.id)', '- public.bank_line_refunded_cents(l.id) - public.bank_line_deposited_cents(l.id)'),
    -- set aside, a payout's arrival, a transfer between own accounts and a returned payment ask this
    ('bank_line_is_unmapped', 'public.bank_line_refunded_cents(l.id) = 0', 'public.bank_line_refunded_cents(l.id) = 0 and public.bank_line_deposited_cents(l.id) = 0'),
    ('bank_lines_standing', $a$    -- the entries that stand: an income of money in$a$, $b$    select d.line_id, 'deposit', d.amount_cents, false
      from public.till_deposit_matches d join moved m on m.id = d.line_id
    union all
    -- the entries that stand: an income of money in$b$),
    -- the commands that make a movement in a customer's payment, or a supplier's refund
    ('match_bank_line_v1', v_refund, v_carries || v_refund),
    ('allocate_bank_line_v1', v_refund, v_carries || v_refund),
    ('take_bank_line_payment_v1', v_refund, v_carries || v_refund),
    ('attach_bank_line_payment_v1', v_refund, v_carries || v_refund),
    ('match_bank_line_supplier_credit_v1', '  if v_line.amount_cents <= 0 then', v_carries || '  if v_line.amount_cents <= 0 then'),
    -- the undoing an app of the last release offers for a movement it reads as matched
    ('unmatch_bank_line_in_v1', $a$  -- The same request again answers what it answered and changes nothing.$a$,
                                v_carries || $b$  -- The same request again answers what it answered and changes nothing.$b$),
    ('bank_line_supplier_money', $a$and public.bank_line_status(l) = 'open'$a$, $b$and public.bank_line_status(l) = 'open' and public.bank_line_deposited_cents(l.id) = 0$b$),
    ('bank_statement_lines_v1', '  v_opens_bills boolean;', $b$  v_opens_bills boolean;
  v_deposits jsonb;$b$),
    ('bank_statement_lines_v1', '  v_opens_bills := ', $b$  v_deposits := public.till_deposits_open(v_ws);
  v_opens_bills := $b$),
    ('bank_statement_lines_v1', '      || public.bank_line_supplier_money(l, v_pays_bills, v_reads_bills, v_opens_bills)',
     $b$      || public.bank_line_supplier_money(l, v_pays_bills, v_reads_bills, v_opens_bills)
      -- the money of the till: deposits carried, deposits to match
      || public.bank_line_till_money(l, v_deposits, public.has_permission(v_ws, 'issueInvoices'))$b$),
    -- a payment made from the drawer is no payment of the bank
    ('bank_statement_lines_v1', $a$where p.workspace_id = l.workspace_id and p.state = 'reported'$a$,
     $b$where p.workspace_id = l.workspace_id and p.state = 'reported' and not public.outgoing_payment_from_till(p.id)$b$),
    ('reconcile_bank_line_out_v1', $a$  if v_pay.state <> 'reported' then$a$, $b$  if public.outgoing_payment_from_till(v_pay.id) then
    raise exception 'this bill was paid from the drawer of the till: no movement of the bank answers it' using errcode = 'DKB02';
  end if;
  if v_pay.state <> 'reported' then$b$),
    ('counter_cash_entry_v1', $a$  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest, v_result);$a$,
     $b$  if v_entry.purchase_document_id is not null then
    v_result := v_result || jsonb_build_object('bill', public.till_bill_settle_at_drawer(v_entry, v_me, p_request_id));
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest, v_result);$b$),
    ('till_postings', $a$  return jsonb_build_object('entries', to_jsonb(v_entries), 'unissued', to_jsonb(v_loose));$a$,
     $b$  for a in select x.* from public.till_deposit_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, p_currency, p_unassigned) x loop
    if a.loose and a.day <@ p_unissued then v_loose := array_append(v_loose, a.entry); else v_entries := array_append(v_entries, a.entry); end if;
  end loop;
  return jsonb_build_object('entries', to_jsonb(v_entries), 'unissued', to_jsonb(v_loose));$b$),
    ('period_check_till', $a$    from (select m.reason, m.qualifier, sum(m.amount)::bigint as total
            from public.till_session_moves(p_workspace_id, p_issuer_site_id, p_tz, v_unassigned) m$a$,
     $b$    from (select m.reason, m.qualifier,
                 -- what arrived or was recorded for its bill is no longer open
                 (sum(m.amount) - case when m.reason is null then coalesce((select sum(x.amount)
                    from public.till_transit_matched(p_workspace_id, p_issuer_site_id, v_unassigned, p_to) x where x.qualifier = m.qualifier), 0) else 0 end)::bigint as total
            from public.till_session_moves(p_workspace_id, p_issuer_site_id, p_tz, v_unassigned) m$b$),
    ('period_check_till', 'group by 1, 2 having sum(m.amount) <> 0) g', 'group by 1, 2) g'),
    ('period_check_till', '    left join public.counter_cash_reasons r on r.workspace_id = p_workspace_id and r.code = g.reason and not r.builtin;',
     $b$    left join public.counter_cash_reasons r on r.workspace_id = p_workspace_id and r.code = g.reason and not r.builtin
   where g.total <> 0;$b$),
    ('compute_postings', $a$          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));$a$,
     $b$          || public.posting_line(p_issuer_site_id, case when public.outgoing_payment_from_till(pay.payment_id) then 'clearing' else 'bank' end,
               case when public.outgoing_payment_from_till(pay.payment_id) then 'supplier_bill' end, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));$b$)
  ) as p(fn, old, new) loop
    v_new := pg_temp.anchor_replace(pg_get_functiondef(('public.' || r.fn)::regproc), r.old, r.new);
    if v_new is null then
      raise exception '% is not the function this patch was written for: %', r.fn, r.old using errcode = 'P0001';
    end if;
    execute v_new;
  end loop;
end
$patch$;

revoke execute on function public.till_match_never_edited() from public, anon, authenticated;
revoke execute on function public.bank_line_deposited_cents(uuid) from public, anon, authenticated;
revoke execute on function public.till_deposit_left(uuid) from public, anon, authenticated;
revoke execute on function public.till_deposits_open(uuid) from public, anon, authenticated;
revoke execute on function public.bank_line_till_money(public.bank_statement_lines, jsonb, boolean) from public, anon, authenticated;
revoke execute on function public.bank_line_till_answer(uuid) from public, anon, authenticated;
revoke execute on function public.outgoing_payment_from_till(uuid) from public, anon, authenticated;
revoke execute on function public.till_bill_left(public.counter_cash_entries) from public, anon, authenticated;
revoke execute on function public.till_bill_day(public.counter_cash_entries) from public, anon, authenticated;
revoke execute on function public.till_bill_block(public.counter_cash_entries, uuid) from public, anon, authenticated;
revoke execute on function public.till_bill_settle(public.counter_cash_entries, uuid, uuid) from public, anon, authenticated;
revoke execute on function public.till_bill_settle_at_drawer(public.counter_cash_entries, uuid, uuid) from public, anon, authenticated;
revoke execute on function public.till_bill_entry(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.till_bill_hand_payments(public.counter_cash_entries) from public, anon, authenticated;
revoke execute on function public.till_transit_matched(uuid, uuid, boolean, date) from public, anon, authenticated;
revoke execute on function public.till_deposit_postings(uuid, uuid, date, date, text, boolean) from public, anon, authenticated;
revoke execute on function public.match_bank_line_till_deposit_v1(uuid, uuid, uuid) from public, anon;
revoke execute on function public.unmatch_bank_line_till_deposit_v1(uuid, text, uuid) from public, anon;
revoke execute on function public.till_bill_settle_v1(uuid, uuid) from public, anon;
revoke execute on function public.till_bill_link_v1(uuid, uuid, uuid) from public, anon;
revoke execute on function public.till_bills_waiting_v1(uuid) from public, anon;
grant execute on function public.match_bank_line_till_deposit_v1(uuid, uuid, uuid) to authenticated;
grant execute on function public.unmatch_bank_line_till_deposit_v1(uuid, text, uuid) to authenticated;
grant execute on function public.till_bill_settle_v1(uuid, uuid) to authenticated;
grant execute on function public.till_bill_link_v1(uuid, uuid, uuid) to authenticated;
grant execute on function public.till_bills_waiting_v1(uuid) to authenticated;

-- Both columns say who matched the money, not whose it is.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('till_deposit_matches', 'actor_member_id', 'stays', null, 'says who did it, not whose it is'),
('till_bill_payments', 'actor_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1497);
