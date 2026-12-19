-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one append-only table; one nullable column on the line, which an app of the last release ignores; one command and
--  one helper; reopen_bank_line_v1 and bank_statement_lines_v1 patched at anchors. A pair reads set aside as a
--  transfer between own accounts, as the last release already reads it, and reopening either line still answers the
--  line it names)
--
-- #5285 (#5205 PR 1, under #5136 "What a line can become") -- the two lines of a transfer between the business's own
-- accounts close each other. 2,000.00 leaves the current account on 31 Dec and reaches the savings account on 2 Jan:
-- the debit and the credit are proposed to each other, confirmed once, and both lines are finished.
--
--   pair_bank_lines_v1(p_line_id, p_other_line_id, p_request_id) pairs a debit and a credit of two different accounts
--   of the business, of the same amount and currency, whose value days are within bank.match_window_days. Each side is
--   open (unmapped), or already set aside as 'own_transfer' with no pair. The two rows are locked in the order of
--   their ids. Both end set aside as 'own_transfer' and name each other (bank_statement_lines.paired_line_id, unique);
--   a side that was open gets its closing record, one already set aside keeps its own. The pair is recorded once
--   (bank_line_pairs). Right: the one L8 asks for each line (issueInvoices for money in, recordOutgoingPayments for
--   money out), with the gates of set_aside_bank_line_v1 (an assistant's token refused, bankImport, the bank's actor
--   check). The same request id answers the same.
--   reopen_bank_line_v1 of either side frees both: each closing record gets its reopening, with the same reason.
--   bank_statement_lines_v1 returns the line a paired line names ('paired_line') and, for the person who may decide
--   both sides, the lines of the business's other accounts that fit ('pair_candidates'): the bank's transfers first,
--   then the nearest value day. A side that has not arrived yet leaves its line open: nothing is proposed.
--
-- A transfer changes no posting: a pair writes no ledger entry and no posting, as setting a line aside writes none.
--
-- Refusals of the new command: 42501 (a stranger, a member without the right of either side, an assistant's token),
-- DKN01 (an unknown line, or one of another business), 0A000 (bankImport off), DKB02 (no request id, a line to review
-- first, a duplicate, two lines of one account or of no account, two movements of one direction, another amount or
-- currency, value days further apart than the window), DKG30 (a request id used for another pair), DKB01 (a line no
-- longer open or already paired).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the record of a pair ────────────────────────────────────────────────────
create table public.bank_line_pairs (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  debit_line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  credit_line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check (debit_line_id <> credit_line_id),
  constraint bank_line_pairs_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_pairs');
select public.ensure_table_guards('public.bank_line_pairs', array['viewFinances', 'issueInvoices'], null);
create index bank_line_pairs_debit on public.bank_line_pairs (debit_line_id);
create index bank_line_pairs_credit on public.bank_line_pairs (credit_line_id);

-- ── the line: the other side of its transfer ────────────────────────────────
-- audience: all row readers (the line of another own account a transfer joins it to, read by whoever reads the line)
alter table public.bank_statement_lines
  add column paired_line_id uuid references public.bank_statement_lines(id) on delete set null;
alter table public.bank_statement_lines
  add constraint bank_statement_lines_paired
    check (paired_line_id is null or (state = 'set_aside' and paired_line_id <> id));
-- A line is the other side of one transfer at most.
create unique index bank_statement_lines_paired_once
  on public.bank_statement_lines (paired_line_id) where paired_line_id is not null;

-- ── which side may be paired ────────────────────────────────────────────────
-- A line of an account, with no pair: open and carrying nothing, or set aside as a transfer between own accounts.
create or replace function public.bank_line_pairable(l public.bank_statement_lines)
returns boolean language sql stable set search_path = public as $fn$
  select l.bank_account_id is not null and l.paired_line_id is null
     and ((l.state = 'open' and public.bank_line_status(l) = 'open' and public.bank_line_is_unmapped(l))
          or (l.state = 'set_aside' and exists (select 1 from public.bank_line_closures c
                                                where c.id = l.closure_id and c.kind = 'own_transfer')));
$fn$;
revoke execute on function public.bank_line_pairable(public.bank_statement_lines) from public, anon, authenticated;

-- ── the pair ────────────────────────────────────────────────────────────────
create or replace function public.pair_bank_lines_v1(p_line_id uuid, p_other_line_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_amount bigint;
  v_other_ws uuid;
  v_other_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_other public.bank_statement_lines;
  v_side public.bank_statement_lines;
  v_done public.bank_line_pairs;
  v_window int;
  v_closure uuid;
  v_pair uuid;
begin
  -- Authorised first, locked after. Each side asks the right of its direction: money in is the biller's, money out the
  -- payer's. A line of another business reads as an unknown one.
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  select workspace_id, amount_cents into v_other_ws, v_other_amount
    from public.bank_statement_lines where id = p_other_line_id;
  if v_other_ws is distinct from v_ws then
    raise exception 'you may not do this for the bank statements' using errcode = 'DKN01';
  end if;
  perform public.bank_import_actor(v_ws,
    case when v_other_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The two rows are locked in the order of their ids: two pairings of crossed lines wait, they never deadlock.
  perform 1 from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  select * into v_other from public.bank_statement_lines where id = p_other_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_pairs where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if least(v_done.debit_line_id, v_done.credit_line_id) <> least(p_line_id, p_other_line_id)
       or greatest(v_done.debit_line_id, v_done.credit_line_id) <> greatest(p_line_id, p_other_line_id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_done.id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' or v_other.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' or v_other.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if v_line.bank_account_id is null or v_other.bank_account_id is null
     or v_line.bank_account_id = v_other.bank_account_id then
    raise exception 'a transfer between own accounts joins two different accounts' using errcode = 'DKB02';
  end if;
  if (v_line.amount_cents > 0) = (v_other.amount_cents > 0) then
    raise exception 'a transfer leaves one account and reaches the other' using errcode = 'DKB02';
  end if;
  if v_line.currency <> v_other.currency or v_line.amount_cents <> -v_other.amount_cents then
    raise exception 'the two movements differ in amount or currency' using errcode = 'DKB02';
  end if;
  v_window := (public.setting_value(v_ws, 'bank.match_window_days') #>> '{}')::int;
  if abs(v_line.value_date - v_other.value_date) > v_window then
    raise exception 'the two movements are further apart than the matching window' using errcode = 'DKB02';
  end if;
  if not public.bank_line_pairable(v_line) or not public.bank_line_pairable(v_other) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_pairs (workspace_id, debit_line_id, credit_line_id, request_id, actor_member_id)
  values (v_ws,
          case when v_line.amount_cents < 0 then p_line_id else p_other_line_id end,
          case when v_line.amount_cents < 0 then p_other_line_id else p_line_id end,
          p_request_id, v_me)
  returning id into v_pair;
  -- Each side ends set aside as a transfer between own accounts and names the other. A side that was open gets its
  -- closing record; one already set aside so keeps its own. Nothing is posted: a transfer moves no balance of the
  -- business.
  for v_side in select * from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id loop
    v_closure := v_side.closure_id;
    if v_side.state = 'open' then
      insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
      values (v_ws, v_side.id, 'set_aside', 'own_transfer', '', gen_random_uuid(), v_me)
      returning id into v_closure;
    end if;
    update public.bank_statement_lines
       set state = 'set_aside', closure_id = v_closure,
           paired_line_id = case when v_side.id = p_line_id then p_other_line_id else p_line_id end
     where id = v_side.id;
  end loop;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_pair,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.pair_bank_lines_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.pair_bank_lines_v1(uuid, uuid, uuid) to authenticated;

-- ── reopening either side frees both ────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.reopen_bank_line_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_id uuid;
$o$,
    $n$  v_id uuid;
  v_other public.bank_statement_lines;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
$o$,
    $n$  -- #5285: a line paired with another is locked with it, in the order of their ids.
  perform 1 from public.bank_statement_lines
   where id in (p_line_id, (select x.paired_line_id from public.bank_statement_lines x where x.id = p_line_id))
   order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null
   where id = p_line_id
  returning * into v_line;
$o$,
    $n$  -- #5285: the other side of a transfer between own accounts is freed too, by the right of its direction.
  if v_line.paired_line_id is not null then
    select * into v_other from public.bank_statement_lines where id = v_line.paired_line_id;
    perform public.bank_import_actor(v_ws,
      case when v_other.amount_cents > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  end if;
  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null, paired_line_id = null
   where id = p_line_id
  returning * into v_line;
  if v_other.id is not null then
    insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
    values (v_ws, v_other.id, v_other.closure_id, v_reason, gen_random_uuid(), v_me);
    update public.bank_statement_lines
       set state = 'open', closure_id = null, paired_line_id = null
     where id = v_other.id;
  end if;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.reopen_bank_line_v1(uuid, text, uuid) from public, anon;
grant execute on function public.reopen_bank_line_v1(uuid, text, uuid) to authenticated;

-- ── the lines: the other side of a pair, and the lines that could be ────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'bill_payment', l.outgoing_payment_id is not null and exists (
$o$,
    $n$      -- #5285: the line of another own account a transfer joins this one to.
      'paired_line', case when l.paired_line_id is not null then
          (select jsonb_build_object('id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                    'amount_cents', o.amount_cents,
                    'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                        o.account))
             from public.bank_statement_lines o where o.id = l.paired_line_id) end,
      -- #5285: the lines of the business's other accounts that could be the other side of a transfer: the opposite
      -- amount in the same currency, value days within the matching window, the bank's transfers first, the nearest
      -- day next; for the person who may decide both sides.
      'pair_candidates', case
        when v_takes_payouts and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name, 'kind', o.kind,
                     'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                         o.account))
                     order by (o.kind in ('transfer', 'instantTransfer')) is not true,
                              abs(o.value_date - l.value_date), o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id <> l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency
              and abs(o.value_date - l.value_date)
                  <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
              and public.bank_line_pairable(o)), '[]'::jsonb)
        else '[]'::jsonb end,
      'bill_payment', l.outgoing_payment_id is not null and exists (
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1217);
