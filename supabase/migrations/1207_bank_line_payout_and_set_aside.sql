-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two append-only tables; two line states, 'payout' and 'set_aside', which an app of the last release does not
--  know: it counts such a line as a row it cannot read and leaves it out (#3913); three commands;
--  match_bank_line_v1, take_bank_line_payment_v1 and bank_statement_lines_v1 patched at anchors)
--
-- #5136 checkpoint 4b -- the last two ends of a bank line, and their undo (rows L6, L8 and L9 of "What a line can
-- become").
--
--   L6  money in is the arrival of a provider's payout (link_bank_line_payout_v1): the line names the payout
--       (provider_payouts, 0687) and the payout is marked arrived by it. The payout's payments are settled by the
--       provider's own facts and its receipt is posted from the provider's report (provider_settlement_postings):
--       the line is evidence, and NOTHING is posted here. The payout is of the line's business, in the line's
--       currency, of exactly the line's amount, did not fail and was not cancelled, and arrived by no other line.
--       Right: issueInvoices, as L1.
--   L8  any line is set aside (set_aside_bank_line_v1) with a kind (bank fee, tax, transfer between own accounts,
--       private, other) and a note, which "other" requires. Set aside records only that the line needs no match:
--       no expense is recorded, no transfer is balanced, nothing is posted. Right: the line's own, issueInvoices
--       for money in and recordOutgoingPayments for money out.
--   L9  either is undone with a reason (reopen_bank_line_v1), by the same right: the line is open again, and a
--       payout it named may arrive by another line. The record of the end and of its undo stays.
--
-- Each command takes a request id; the same request answers what it answered. A line set aside or a payout's
-- arrival is matched, taken or reconciled by nobody until it is reopened; it leaves the bank's count (the count is
-- 'open' and 'review', bank_statements_v1, unchanged).
--
-- Refusals of the new commands: 42501 (a stranger, a member without the right, an assistant's token: the bank's
-- actor check), DKN01 (an unknown line), 0A000 (bankImport off), DKB02 (no request id, no reason, an unknown kind or
-- payout, a note or reason too long, "other" without a note, a line to review first, a duplicate, the wrong
-- direction, another currency or amount, a payout that failed), DKG30 (a request id used for another request), DKB01
-- (decided meanwhile: the line is no longer open, or the payout arrived by another line, or the line is not closed).
-- match_bank_line_v1 and take_bank_line_payment_v1 refuse a closed line with DKB01.

-- ── the records ─────────────────────────────────────────────────────────────
create table public.bank_line_closures (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  ending text not null check (ending in ('payout', 'set_aside')),
  payout_id uuid references public.provider_payouts(id),
  kind text check (kind in ('bank_fee', 'tax', 'own_transfer', 'private', 'other')),
  note text not null default '' check (char_length(note) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((ending = 'payout') = (payout_id is not null)),
  check ((ending = 'set_aside') = (kind is not null)),
  constraint bank_line_closures_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_closures');
select public.ensure_table_guards('public.bank_line_closures', array['viewFinances', 'issueInvoices'], null);
create index bank_line_closures_line on public.bank_line_closures (line_id);
create index bank_line_closures_payout on public.bank_line_closures (payout_id) where payout_id is not null;

create table public.bank_line_reopenings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  closure_id uuid not null references public.bank_line_closures(id),
  reason text not null check (char_length(reason) between 1 and 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_reopenings_once unique (closure_id),
  constraint bank_line_reopenings_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_reopenings');
select public.ensure_table_guards('public.bank_line_reopenings', array['viewFinances', 'issueInvoices'], null);
create index bank_line_reopenings_line on public.bank_line_reopenings (line_id);

-- ── the line: two more states, the end it is closed by, the payout it names ─
alter table public.bank_statement_lines drop constraint bank_statement_lines_state_check;
alter table public.bank_statement_lines add constraint bank_statement_lines_state_check
  check (state in ('open', 'review', 'duplicate', 'payout', 'set_aside'));
-- audience: all row readers (which end closes a line and the payout it names, read by whoever reads the line)
alter table public.bank_statement_lines
  add column closure_id uuid references public.bank_line_closures(id),
  add column payout_id uuid references public.provider_payouts(id);
alter table public.bank_statement_lines
  add constraint bank_statement_lines_closed check ((state in ('payout', 'set_aside')) = (closure_id is not null)),
  add constraint bank_statement_lines_payout check ((state = 'payout') = (payout_id is not null)),
  add constraint bank_statement_lines_payout_in check (payout_id is null or amount_cents > 0),
  add constraint bank_statement_lines_closed_alone
    check (closure_id is null or (payment_ledger_id is null and outgoing_payment_id is null));
-- A payout arrives by one movement.
create unique index bank_statement_lines_payout_once
  on public.bank_statement_lines (payout_id) where payout_id is not null;

-- the patches below replace text at asserted anchors
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── a closed line settles nothing until it is reopened ──────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.match_bank_line_v1(uuid, uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    raise exception 'a duplicate movement settles nothing' using errcode = 'DKB02';
  end if;
$o$,
    $n$    raise exception 'a duplicate movement settles nothing' using errcode = 'DKB02';
  end if;
  -- #5136 L6, L8: a payout's arrival or a line set aside is reopened first.
  if v_line.state in ('payout', 'set_aside') then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
$n$);
  if v_def is null then raise exception 'match_bank_line_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.match_bank_line_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.match_bank_line_v1(uuid, uuid, text, text) to authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.take_bank_line_payment_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
$o$,
    $n$    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
  -- #5136 L6, L8: a payout's arrival or a line set aside is reopened first.
  if v_line.state in ('payout', 'set_aside') then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
$n$);
  if v_def is null then raise exception 'take_bank_line_payment_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.take_bank_line_payment_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.take_bank_line_payment_v1(uuid, uuid, uuid) to authenticated;

-- ── L6: money in is the arrival of a provider's payout ──────────────────────
create or replace function public.link_bank_line_payout_v1(p_line_id uuid, p_payout_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_closures;
  v_payout public.provider_payouts;
  v_closure uuid;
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
  select * into v_done from public.bank_line_closures
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.payout_id is distinct from p_payout_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'closure_id', v_done.id, 'payout_id', v_done.payout_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is no payout''s arrival' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out is no payout''s arrival' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  select * into v_payout from public.provider_payouts
   where id = p_payout_id and workspace_id = v_ws for update;
  if v_payout.id is null then
    raise exception 'unknown payout' using errcode = 'DKB02';
  end if;
  if v_payout.status in ('failed', 'canceled') then
    raise exception 'this payout did not reach the bank' using errcode = 'DKB02';
  end if;
  if v_payout.currency <> v_line.currency then
    raise exception 'the payout is in another currency than the movement' using errcode = 'DKB02';
  end if;
  if v_payout.amount_cents <> v_line.amount_cents then
    raise exception 'the payout and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.bank_statement_lines o where o.payout_id = p_payout_id) then
    raise exception 'this payout already arrived by another movement' using errcode = 'DKB01';
  end if;
  -- The line is evidence of the arrival: the payout's receipt is the provider's report's posting, never this.
  insert into public.bank_line_closures (workspace_id, line_id, ending, payout_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'payout', p_payout_id, p_request_id, v_me)
  returning id into v_closure;
  update public.bank_statement_lines
     set state = 'payout', payout_id = p_payout_id, closure_id = v_closure
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'closure_id', v_closure, 'payout_id', p_payout_id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.link_bank_line_payout_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.link_bank_line_payout_v1(uuid, uuid, uuid) to authenticated;

-- ── L8: any line set aside, with a kind and a note ──────────────────────────
create or replace function public.set_aside_bank_line_v1(p_line_id uuid, p_kind text, p_note text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_closures;
  v_note text := btrim(coalesce(p_note, ''));
  v_closure uuid;
begin
  -- Authorised first, locked after. The right follows the line: money in is the biller's, money out the payer's.
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_closures
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.kind is distinct from p_kind then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'closure_id', v_done.id, 'kind', v_done.kind,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if p_kind is null or p_kind not in ('bank_fee', 'tax', 'own_transfer', 'private', 'other') then
    raise exception 'unknown kind of movement set aside' using errcode = 'DKB02';
  end if;
  if char_length(v_note) > 300 then
    raise exception 'the note is longer than 300 characters' using errcode = 'DKB02';
  end if;
  if p_kind = 'other' and v_note = '' then
    raise exception 'say what this movement is' using errcode = 'DKB02';
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- Set aside records that the line needs no match. It records no expense and balances no transfer.
  insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
  values (v_ws, p_line_id, 'set_aside', p_kind, v_note, p_request_id, v_me)
  returning id into v_closure;
  update public.bank_statement_lines
     set state = 'set_aside', closure_id = v_closure
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'closure_id', v_closure, 'kind', p_kind,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.set_aside_bank_line_v1(uuid, text, text, uuid) from public, anon;
grant execute on function public.set_aside_bank_line_v1(uuid, text, text, uuid) to authenticated;

-- ── L9 for L6 and L8: the line reopened, with a reason ──────────────────────
create or replace function public.reopen_bank_line_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_reopenings;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_closure uuid;
  v_id uuid;
begin
  -- The right of the line's direction (a payout's arrival is money in: the biller's).
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_reopenings
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'reopening_id', v_done.id, 'closure_id', v_done.closure_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the movement is reopened' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  v_closure := v_line.closure_id;
  if v_closure is null then
    raise exception 'this movement is neither set aside nor a payout''s arrival' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
  values (v_ws, p_line_id, v_closure, v_reason, p_request_id, v_me)
  returning id into v_id;
  -- Open again: a payout it named may arrive by another line; nothing was posted, so nothing is reversed.
  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'reopening_id', v_id, 'closure_id', v_closure,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.reopen_bank_line_v1(uuid, text, uuid) from public, anon;
grant execute on function public.reopen_bank_line_v1(uuid, text, uuid) to authenticated;

-- ── the lines, with what L6 and L8 need ─────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_pays_bills boolean;
$o$,
    $n$  v_pays_bills boolean;
  v_takes_payouts boolean;
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
$o$,
    $n$  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L6: the payouts money in could be the arrival of, for the person who may say so.
  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'bill_payment', l.outgoing_payment_id is not null and exists (
$o$,
    $n$      -- #5136 L8: the kind and the note of a line set aside.
      'set_aside', case when l.state = 'set_aside' then
          (select jsonb_build_object('kind', c.kind, 'note', c.note)
             from public.bank_line_closures c where c.id = l.closure_id) end,
      -- #5136 L6: the payout whose arrival the line is.
      'payout', case when l.payout_id is not null then
          (select jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
             from public.provider_payouts p where p.id = l.payout_id) end,
      -- #5136 L6: the payouts of the line's currency and amount that arrived by no line yet, nearest day first.
      'payout_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
                     order by abs(coalesce(p.arrival_date, l.value_date) - l.value_date), p.payout_id)
             from public.provider_payouts p
            where p.workspace_id = l.workspace_id and p.currency = l.currency
              and p.amount_cents = l.amount_cents and p.status not in ('failed', 'canceled')
              and not exists (select 1 from public.bank_statement_lines o where o.payout_id = p.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      'bill_payment', l.outgoing_payment_id is not null and exists (
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1207);
