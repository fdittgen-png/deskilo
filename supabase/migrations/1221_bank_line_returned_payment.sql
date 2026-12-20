-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one command and one helper; one column on the record of a pair, with a default; one more kind a line set aside
--  may have, which an app of the last release reads as "other"; bank_statement_lines_v1 patched at one anchor with one
--  more key. Every call an app of the last release makes is answered as before)
--
-- #5286 (#5205 PR 2, under #5136 "What a line can become") -- a payment out that came back names its original and
-- opens the bill again. A transfer of 300.00 to a supplier comes back five days later: the person confirms the return,
-- the bill is due again, and both lines say what they are.
--
--   return_bank_line_out_v1(p_line_id, p_return_line_id, p_reason, p_request_id) takes a debit (p_line_id) and a later
--   credit of the same account, amount and currency (p_return_line_id). The debit is open: it reconciles its payments,
--   or nothing. The credit is open and carries nothing. The two rows are locked in the order of their ids. In one
--   transaction each payment the debit carries is unlinked from it (unreconcile_bank_line_out_v1) and each payment of a
--   payable it made is reversed (reverse_purchase_allocation_v1), both with the reason given and both called as they
--   are: the payable is due again. A debit that reconciles nothing is paired alone. Both lines end set aside as
--   'returned' and name each other (bank_statement_lines.paired_line_id, 1219); the pair is recorded once
--   (bank_line_pairs, kind 'returned'). Right: recordOutgoingPayments, with the gates of the undo (an assistant's
--   token refused, bankImport, the bank's actor check). The same request id answers the same.
--   reopen_bank_line_v1 of either side frees both (1219): the payments stay reversed.
--   bank_statement_lines_v1 proposes for an open credit the debits of its account it could bring back
--   ('return_candidates'): of its amount and currency, not later than it, the nearest day first, for the person who
--   may undo a payment out.
--
-- Refusals of the new command: 42501 (a stranger, a member without the right, an assistant's token), DKN01 (an unknown
-- line, or one of another business), 0A000 (bankImport off), DKB02 (no request id, no reason or one longer than 300
-- characters, a line to review first, a duplicate, a credit as the original or a debit as the return, two lines of
-- different accounts or of no account, another amount or currency, a return before the payment), DKG30 (a request id
-- used for another return), DKB01 (a line no longer open, already paired, or the credit carries something).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── a line set aside as a payment that came back ────────────────────────────
alter table public.bank_line_closures drop constraint bank_line_closures_kind_check;
alter table public.bank_line_closures add constraint bank_line_closures_kind_check
  check (kind in ('bank_fee', 'tax', 'own_transfer', 'private', 'other', 'returned'));

-- ── the record of a pair: a transfer between own accounts, or a payment and its return ──
-- audience: all row readers (what a pair is, read by whoever reads the record of the pair)
alter table public.bank_line_pairs
  add column kind text not null default 'own_transfer';
alter table public.bank_line_pairs
  add constraint bank_line_pairs_kind check (kind in ('own_transfer', 'returned'));

-- ── which debit may be returned ─────────────────────────────────────────────
-- Money out of an account, open (reconciling its payments, or nothing), paired with nothing, paying back no refund.
create or replace function public.bank_line_returnable(l public.bank_statement_lines)
returns boolean language sql stable set search_path = public as $fn$
  select l.amount_cents < 0 and l.bank_account_id is not null and l.state = 'open'
     and l.paired_line_id is null and l.invoice_id is null and l.closure_id is null;
$fn$;
revoke execute on function public.bank_line_returnable(public.bank_statement_lines) from public, anon, authenticated;

-- ── the return ──────────────────────────────────────────────────────────────
create or replace function public.return_bank_line_out_v1(
  p_line_id uuid, p_return_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_back_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_back public.bank_statement_lines;
  v_side public.bank_statement_lines;
  v_done public.bank_line_pairs;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_payments uuid[];
  v_payment uuid;
  v_step uuid;
  v_alloc public.purchase_settlement_allocations;
  v_revision int;
  v_closure uuid;
  v_pair uuid;
begin
  -- Authorised first, locked after: the right of the undo of a payment out, for both lines. A line of another business
  -- reads as an unknown one.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  select workspace_id into v_back_ws from public.bank_statement_lines where id = p_return_line_id;
  if v_back_ws is distinct from v_ws then
    raise exception 'you may not do this for the bank statements' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The two rows are locked in the order of their ids, as a pair of own accounts locks them.
  perform 1 from public.bank_statement_lines where id in (p_line_id, p_return_line_id) order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  select * into v_back from public.bank_statement_lines where id = p_return_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_pairs where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.kind <> 'returned' or v_done.debit_line_id <> p_line_id or v_done.credit_line_id <> p_return_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'paired_line_id', p_return_line_id, 'pair_id', v_done.id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the payment came back' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  if v_line.state = 'review' or v_back.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' or v_back.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents >= 0 or v_back.amount_cents <= 0 then
    raise exception 'a return is money in that brings back money out' using errcode = 'DKB02';
  end if;
  if v_line.bank_account_id is null or v_back.bank_account_id is distinct from v_line.bank_account_id then
    raise exception 'a payment comes back to the account it left' using errcode = 'DKB02';
  end if;
  if v_line.currency <> v_back.currency or v_line.amount_cents <> -v_back.amount_cents then
    raise exception 'the two movements differ in amount or currency' using errcode = 'DKB02';
  end if;
  if v_back.value_date < v_line.value_date then
    raise exception 'the money came back before it left' using errcode = 'DKB02';
  end if;
  if not public.bank_line_returnable(v_line) or v_back.state <> 'open' or not public.bank_line_pairable(v_back) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- Each payment the debit carries, the first one first: unlinked from the line (the payment is reported again), then
  -- each payment of a payable it made reversed (the payable is due again). Both are called as they are, each with a
  -- request id of its own drawn from this one.
  select coalesce(array_agg(x.payment_id order by x.rank, x.at, x.payment_id), '{}') into v_payments
    from (select v_line.outgoing_payment_id as payment_id, 0 as rank, v_line.matched_at as at
          union all
          select b.outgoing_payment_id, 1, b.created_datetime
            from public.bank_line_payments b where b.line_id = p_line_id) x
   where x.payment_id is not null;
  foreach v_payment in array v_payments loop
    v_step := md5(p_request_id::text || v_payment::text)::uuid;
    perform public.unreconcile_bank_line_out_v1(p_line_id, v_reason, v_step, v_payment);
    for v_alloc in
      select a.* from public.purchase_settlement_allocations a
       where a.workspace_id = v_ws and a.payment_id = v_payment and a.kind = 'payment'
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by a.created_datetime, a.id
    loop
      select o.revision into v_revision from public.purchase_obligations o where o.id = v_alloc.obligation_id;
      perform public.reverse_purchase_allocation_v1(v_ws, v_alloc.id, v_revision, v_reason,
        md5(v_step::text || v_alloc.id::text)::uuid);
    end loop;
  end loop;
  insert into public.bank_line_pairs (workspace_id, debit_line_id, credit_line_id, request_id, actor_member_id, kind)
  values (v_ws, p_line_id, p_return_line_id, p_request_id, v_me, 'returned')
  returning id into v_pair;
  -- Each side ends set aside as a payment that came back, with its closing record, and names the other.
  for v_side in select * from public.bank_statement_lines where id in (p_line_id, p_return_line_id) order by id loop
    insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
    values (v_ws, v_side.id, 'set_aside', 'returned', v_reason, gen_random_uuid(), v_me)
    returning id into v_closure;
    update public.bank_statement_lines
       set state = 'set_aside', closure_id = v_closure,
           paired_line_id = case when v_side.id = p_line_id then p_return_line_id else p_line_id end
     where id = v_side.id;
  end loop;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'paired_line_id', p_return_line_id, 'pair_id', v_pair,
    'outgoing_payment_ids', to_jsonb(v_payments), 'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.return_bank_line_out_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.return_bank_line_out_v1(uuid, uuid, text, uuid) to authenticated;

-- ── the lines: the debits a credit could bring back ─────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$        else '[]'::jsonb end,
      'bill_payment', l.outgoing_payment_id is not null and exists (
$o$,
    $n$        else '[]'::jsonb end,
      -- #5286: the debits of the line's account a credit could bring back: of its amount and currency, not later
      -- than it, open, the nearest day first; for the person who may undo a payment out.
      'return_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name,
                     'reconciled', o.outgoing_payment_id is not null)
                     order by l.value_date - o.value_date, o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id = l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency and o.value_date <= l.value_date
              and public.bank_line_returnable(o)), '[]'::jsonb)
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

select public.set_deskilo_schema_version(1221);
