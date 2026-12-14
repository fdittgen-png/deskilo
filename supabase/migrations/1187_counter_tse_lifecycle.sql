-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (five columns and one state more on counter_tse_transactions, one partial unique index, one trigger on
-- counter_till_sessions; counter_tse_begin_v1, counter_tse_record_v1, counter_tse_block, counter_tse_status_v1,
-- counter_tse_transactions_final_guard and counter_receipts_tse_gate restated; counter_receipt_draft_v1 patched at one
-- anchor; two cashier commands and three internal functions new. The upgrade closes the sale transactions left open by
-- an earlier draft revision: they are marked `superseded` for the sweep, nothing signed or failed changes.)
--
-- #4931 -- Germany: a sale's TSE transaction begins at the first recordable activity, keeps one provider identity from
-- then on, and ends with exactly one accounted-for outcome.
--   * The recordable start (to be validated with the provider and the fiscal adviser): the first line of a sale's
--     basket at a till, under the German register obligation with a TSE connected -- the draft that first holds a line,
--     made in an open till session. A price lookup, a quote or an empty basket starts nothing. From that draft on the
--     sale has one transaction: its id (the provider's `tx_id`) and the time of the start are kept here, and the till's
--     client starts it ACTIVE at the TSE (`counter-tse-de`, `lifecycle`). This reads KassenSichV § 2 as "a transaction
--     starts with the beginning of the business event", the reading the issue describes; it is not yet confirmed.
--   * Each change of the basket is an update of the same transaction (the same id, the next draft revision); the
--     provider's latest revision is kept (`provider_revision`), so a finish or a cancellation continues it, never
--     starts a second one.
--   * The payment: the tenders are asked once (split tender: every tender of the sale in one call) and the
--     transaction is finished with them. From that moment the basket waits for the outcome: a change is refused
--     (`tse_paying`) until the sale is paid or cancelled. Once signed or failed, the sale is finalized as recorded
--     (`tse_final`).
--   * One outcome per start: finished (signed), failed (carried in the till's outage, AEAO zu § 146a Nr. 1.14), or
--     cancelled. A cancellation before the tender (the cashier's, or the till's when its basket is emptied: `emptied`),
--     a sale left in a session that closes, and the
--     open transactions an earlier draft revision left behind are marked with their reason (`close_reason`) and
--     closed at the TSE by the till or by the sweep (`counter_tse_sweep_v1`); the TSE's answer is kept
--     (`cancel_answer`). Interrupted and suspended sales keep their transaction open across any time: the next change,
--     the payment, the cancellation or the close of the session ends it.
--   * The finalize checks the whole lifecycle, not only a signature: no other transaction of the sale may still be
--     open (`tse_open`), and the frozen receipt says when the start was recorded.
-- Refusals: DKL01 `tse_open`; DKL02 `tse_action`, `tse_revision`; DKL03 `tse_final`, `tse_paying`, `tse_closing`.

-- ── 1. the lifecycle on the transaction ─────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (the lifecycle beside the TSE's values; the table's readers already read those)
alter table public.counter_tse_transactions add column started_at timestamptz;
alter table public.counter_tse_transactions add column provider_revision int not null default 0
  check (provider_revision >= 0);
alter table public.counter_tse_transactions add column tendered_at timestamptz;
alter table public.counter_tse_transactions add column close_reason text
  check (close_reason is null or close_reason in ('emptied', 'cancelled', 'session_closed', 'superseded'));
alter table public.counter_tse_transactions add column cancel_answer jsonb;
alter table public.counter_tse_transactions
  drop constraint counter_tse_transactions_state_check,
  add constraint counter_tse_transactions_state_check check (state in ('requested', 'unknown', 'signed', 'failed', 'cancelled')),
  add constraint counter_tse_transactions_cancelled check (state <> 'cancelled' or close_reason is not null);

-- the upgrade: a sale's open transactions that an earlier draft revision left behind (a newer revision of the same
-- draft, or a sale already final) are superseded and closed at the TSE by the sweep; the newest open one of a draft
-- stays its transaction. A signed or a failed one is never touched.
update public.counter_tse_transactions t set close_reason = 'superseded'
 where t.receipt_id is not null and t.state in ('requested', 'unknown') and t.close_reason is null
   and (exists (select 1 from public.counter_receipts r where r.workspace_id = t.workspace_id and r.id = t.receipt_id and r.state <> 'draft')
        or exists (select 1 from public.counter_tse_transactions n
                    where n.workspace_id = t.workspace_id and n.receipt_id = t.receipt_id and n.draft_revision > t.draft_revision));
update public.counter_tse_transactions set started_at = created_datetime
 where receipt_id is not null and state in ('requested', 'unknown') and started_at is null;
create unique index counter_tse_transactions_one_open_sale on public.counter_tse_transactions (workspace_id, receipt_id)
  where receipt_id is not null and state in ('requested', 'unknown') and close_reason is null;

-- restates 1067: a cancelled transaction is final too
create or replace function public.counter_tse_transactions_final_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if old.state in ('signed', 'failed', 'cancelled') then
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', old.state),
      'a signed, failed or cancelled TSE transaction is kept as it is');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$fn$;
revoke execute on function public.counter_tse_transactions_final_guard() from public, anon, authenticated;

-- restates 1067: the block says when the start was recorded, and why a transaction was closed
create or replace function public.counter_tse_block(p_tx public.counter_tse_transactions)
returns jsonb language sql stable set search_path = public as $fn$
  select jsonb_strip_nulls(jsonb_build_object(
    'state', p_tx.state, 'tx_id', p_tx.tx_id, 'number', p_tx.tx_number,
    'time_start', p_tx.time_start, 'time_end', p_tx.time_end,
    'signature', p_tx.signature_value, 'signature_counter', p_tx.signature_counter, 'algorithm', p_tx.signature_algorithm,
    'public_key', p_tx.public_key, 'tss_serial_number', p_tx.tss_serial_number,
    'client_serial_number', p_tx.client_serial_number, 'qr_code_data', p_tx.qr_code_data,
    'failure', p_tx.failure_reason, 'start_recorded_at', p_tx.started_at, 'closed', p_tx.close_reason))
$fn$;
revoke execute on function public.counter_tse_block(public.counter_tse_transactions) from public, anon, authenticated;

-- What the edge function needs of a transaction: its ids, its state, how far the provider holds it, what to sign.
create or replace function public.counter_tse_tx_brief(p_tx public.counter_tse_transactions)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'tx_id', p_tx.tx_id, 'state', p_tx.state, 'receipt_id', p_tx.receipt_id, 'revision', p_tx.draft_revision,
    'till_id', p_tx.till_id, 'tss_id', c.tss_id, 'environment', c.environment,
    'client_id', (select k.client_id from public.counter_tse_clients k where k.workspace_id = p_tx.workspace_id and k.till_id = p_tx.till_id),
    'provider_revision', p_tx.provider_revision, 'tendered', p_tx.tendered_at is not null, 'closing', p_tx.close_reason is not null and p_tx.state in ('requested', 'unknown'),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', p_tx.signed_data - 'tendered_minor')),
    'signed', case when p_tx.state = 'signed' then public.counter_tse_block(p_tx) end)
    from (select 1) one left join public.counter_tse_connections c on c.workspace_id = p_tx.workspace_id
$fn$;
revoke execute on function public.counter_tse_tx_brief(public.counter_tse_transactions) from public, anon, authenticated;

-- ── 2. the start, the updates and the end, at each change of the basket ─────────────────────────────────────────────
-- Called by counter_receipt_draft_v1 after the lines are written (a draft always holds a line): the sale's transaction
-- starts with its first line and follows each change. '{}' where no TSE applies; else what the till's client sends to
-- the TSE (`sync`: its start or its update).
create or replace function public.counter_tse_lifecycle_touch(p_workspace_id uuid, p_receipt_id uuid)
returns jsonb language plpgsql volatile set search_path = public as $fn$
declare
  v_rec public.counter_receipts;
  v_till uuid;
  v_open public.counter_tse_transactions;
  v_data jsonb;
begin
  if not public.counter_tse_required(p_workspace_id)
     or not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return '{}'::jsonb;
  end if;
  select * into v_rec from public.counter_receipts r where r.workspace_id = p_workspace_id and r.id = p_receipt_id;
  select s.till_id into v_till from public.counter_till_sessions s where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if v_till is null or v_rec.kind is distinct from 'sale' then
    return '{}'::jsonb;
  end if;
  -- a sale the TSE signed, or failed to sign, is finalized as it was recorded
  if exists (select 1 from public.counter_tse_transactions t
              where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('signed', 'failed')) then
    perform public.refuse('DKL03', '{"reason": "tse_final"}'::jsonb, 'a sale the TSE signed, or failed to sign, is finalized as it was');
  end if;
  select * into v_open from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
     and t.close_reason is null
     for update;
  -- once its payment was asked of the TSE, the basket waits for the outcome or for the cancellation of the sale
  if v_open.id is not null and (v_open.state = 'unknown' or v_open.tendered_at is not null) then
    perform public.refuse('DKL03', '{"reason": "tse_paying"}'::jsonb, 'the TSE is finishing this sale: it is paid or cancelled first');
  end if;
  v_data := jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', public.counter_tse_vat_amounts(p_workspace_id, p_receipt_id),
                               'amounts_per_payment_type', '[]'::jsonb);
  if v_open.id is null then
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data, started_at)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till, v_data, now())
    returning * into v_open;
  else
    update public.counter_tse_transactions set draft_revision = v_rec.revision, signed_data = v_data
     where id = v_open.id returning * into v_open;
  end if;
  return jsonb_build_object('tse', jsonb_build_object('receipt_id', p_receipt_id, 'tx_id', v_open.tx_id, 'action', 'sync'));
end;
$fn$;
revoke execute on function public.counter_tse_lifecycle_touch(uuid, uuid) from public, anon, authenticated;

-- the draft: the lifecycle follows every change of the basket, in the same transaction, and the answer says what the
-- till's client sends to the TSE
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_receipt_draft_v1(uuid, uuid, uuid, int, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$    'issue_receipt', v_state, 'replayed', false);
$o$,
    $n$    'issue_receipt', v_state, 'replayed', false) || public.counter_tse_lifecycle_touch(p_workspace_id, v_rec.id);
$n$);
  if v_new is null then raise exception 'counter_receipt_draft_v1: the TSE lifecycle anchor is not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

-- The cashier's till asks for the sale's open transaction: to start or update it at the TSE (`sync`), or to cancel the
-- sale before its tender (`cancel`; `emptied` when its basket was emptied), which marks it for its cancellation. The transaction already marked for its
-- cancellation is answered when no open one is left; `none` when the sale has no transaction.
create or replace function public.counter_tse_lifecycle_v1(p_workspace_id uuid, p_receipt_id uuid, p_action text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_tx public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_action, '') not in ('sync', 'cancel', 'emptied') or p_receipt_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_action"}'::jsonb, 'a sale''s TSE transaction is synced, or cancelled with its reason');
  end if;
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
   order by (t.close_reason is null) desc, t.created_datetime desc
   limit 1 for update;
  if v_tx.id is null then
    return jsonb_build_object('state', 'none', 'receipt_id', p_receipt_id);
  end if;
  if p_action <> 'sync' and v_tx.close_reason is null then
    update public.counter_tse_transactions set close_reason = case p_action when 'emptied' then 'emptied' else 'cancelled' end
     where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_tx_brief(v_tx);
end;
$fn$;
revoke execute on function public.counter_tse_lifecycle_v1(uuid, uuid, text) from public, anon;
grant execute on function public.counter_tse_lifecycle_v1(uuid, uuid, text) to authenticated;

-- The sweep: the business's transactions marked for their cancellation and not yet closed at the TSE, oldest first,
-- for the till's client to close; and how many remain after them.
create or replace function public.counter_tse_sweep_v1(p_workspace_id uuid, p_limit int default 20)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_limit int := least(greatest(coalesce(p_limit, 20), 1), 100);
begin
  -- who closes a session sweeps after it; a business with no TSE connected has nothing to sweep
  v_me := public.counter_till_or_finance_actor(p_workspace_id);
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return jsonb_build_object('pending', '[]'::jsonb, 'remaining', 0);
  end if;
  return jsonb_build_object(
    'pending', coalesce((select jsonb_agg(public.counter_tse_tx_brief(t) order by t.created_datetime)
                           from (select * from public.counter_tse_transactions x
                                  where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null
                                  order by x.created_datetime limit v_limit) t), '[]'::jsonb),
    'remaining', greatest((select count(*) from public.counter_tse_transactions x
                            where x.workspace_id = p_workspace_id and x.state in ('requested', 'unknown') and x.close_reason is not null) - v_limit, 0));
end;
$fn$;
revoke execute on function public.counter_tse_sweep_v1(uuid, int) from public, anon;
grant execute on function public.counter_tse_sweep_v1(uuid, int) to authenticated;

-- A session that closes closes out the transactions of its sales left as drafts: each is marked for its cancellation.
create or replace function public.counter_tse_session_closed()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if not (old.state = 'open' and new.state = 'closed') then
    return new;
  end if;
  update public.counter_tse_transactions t set close_reason = 'session_closed'
    from public.counter_receipts r
   where r.workspace_id = new.workspace_id and r.till_session_id = new.id and r.state = 'draft'
     and t.workspace_id = r.workspace_id and t.receipt_id = r.id
     and t.state in ('requested', 'unknown') and t.close_reason is null;
  return new;
end;
$fn$;
revoke execute on function public.counter_tse_session_closed() from public, anon, authenticated;
create trigger counter_tse_session_closed after update of state on public.counter_till_sessions
  for each row execute function public.counter_tse_session_closed();

-- ── 3. the payment and the outcome ──────────────────────────────────────────────────────────────────────────────────
-- the payment finishes the sale's open transaction (the one its first line started), asked once with
-- every tender; a sale with none yet (made before its TSE was connected) starts one here. The outcome already
-- recorded for this revision is the answer.
-- restates 1067: 54 of 89 lines change
create or replace function public.counter_tse_begin_v1(p_workspace_id uuid, p_receipt_id uuid, p_expected_revision int, p_tenders jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_till uuid;
  v_tx public.counter_tse_transactions;
  v_vat jsonb;
  v_pay jsonb;
  v_unnamed numeric;
  v_sum bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  select * into v_rec from public.counter_receipts r where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    perform public.refuse('DKL04', '{"reason": "tse_draft"}'::jsonb, 'a sale is signed while it is a draft');
  end if;
  if v_rec.revision <> p_expected_revision then
    perform public.refuse('DKL10', jsonb_build_object('reason', 'revision', 'revision', v_rec.revision), 'the draft moved');
  end if;
  select s.till_id into v_till from public.counter_till_sessions s
   where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if v_till is null then
    perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'a sale is signed at the till of its session');
  end if;
  if not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.draft_revision = v_rec.revision
     and t.state in ('signed', 'failed');
  if v_tx.id is not null then
    return public.counter_tse_tx_brief(v_tx);
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
     and t.close_reason is null
     for update;
  -- asked already: the tenders first asked stand until the outcome
  if v_tx.state = 'unknown' or v_tx.tendered_at is not null then
    return public.counter_tse_tx_brief(v_tx);
  end if;
  if v_tx.id is null and exists (select 1 from public.counter_tse_transactions t
                                  where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id
                                    and t.draft_revision = v_rec.revision) then
    perform public.refuse('DKL03', '{"reason": "tse_closing"}'::jsonb, 'this sale''s transaction was closed at this revision: a change of the basket starts the next one');
  end if;
  -- what is signed: the amounts per VAT rate of the draft's lines, and per payment type of the tenders it will take
  select min(l.vat_percent) filter (where public.counter_tse_vat_rate(l.vat_percent) is null) into v_unnamed
    from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent from public.counter_receipt_lines x
           where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id) l;
  if v_unnamed is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'tse_vat_rate', 'vat_percent', trim_scale(v_unnamed)::text),
      'the TSE knows no such VAT rate');
  end if;
  v_vat := public.counter_tse_vat_amounts(p_workspace_id, p_receipt_id);
  if coalesce(jsonb_typeof(p_tenders), '') <> 'array' or jsonb_array_length(p_tenders) = 0
     or exists (select 1 from jsonb_array_elements(p_tenders) e
                 where coalesce(e ->> 'kind', '') not in ('cash', 'card', 'other')
                    or coalesce(e ->> 'amount_minor', '') !~ '^[0-9]{1,15}$' or (e ->> 'amount_minor')::bigint <= 0) then
    perform public.refuse('DKL02', '{"reason": "tse_tenders"}'::jsonb, 'a sale is signed with the tenders it takes');
  end if;
  select sum((e ->> 'amount_minor')::bigint) into v_sum from jsonb_array_elements(p_tenders) e;
  -- what is paid is what the lines amount to: the TSE signs one sale, never a part of it
  if v_sum <> coalesce((select sum(x.gross_minor) from public.counter_receipt_lines x
                         where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id), 0) then
    perform public.refuse('DKL06', '{"reason": "tender_sum"}'::jsonb, 'the tenders pay what the sale amounts to');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', v_rec.currency) order by p.payment_type), '[]'::jsonb)
    into v_pay
    from (select case when e ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end payment_type,
                 sum((e ->> 'amount_minor')::bigint)::bigint amount
            from jsonb_array_elements(p_tenders) e group by 1) p;
  if v_tx.id is null then
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data, started_at, tendered_at)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                               'tendered_minor', v_sum), now(), now())
    returning * into v_tx;
  else
    update public.counter_tse_transactions set draft_revision = v_rec.revision, tendered_at = now(),
           signed_data = jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_vat, 'amounts_per_payment_type', v_pay,
                                            'tendered_minor', v_sum)
     where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_tx_brief(v_tx);
end;
$fn$;
revoke execute on function public.counter_tse_begin_v1(uuid, uuid, int, jsonb) from public, anon;
grant execute on function public.counter_tse_begin_v1(uuid, uuid, int, jsonb) to authenticated;

-- For the edge function, what the TSE answered. `active`: the provider holds the transaction at this revision (its
-- start or an update); requested -> unknown | signed | failed | cancelled; unknown -> the same; signed, failed and
-- cancelled are final (the same outcome recorded again answers the same, and a late `active` is ignored). A failure
-- opens its till's outage, a signature closes it.
-- restates 1067: the provider's revision, `active` and `cancelled`
create or replace function public.counter_tse_record_v1(p_workspace_id uuid, p_tx_id uuid, p_state text, p_answer jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_tx public.counter_tse_transactions;
  v_outage uuid;
  v_rev int;
begin
  select * into v_tx from public.counter_tse_transactions t where t.workspace_id = p_workspace_id and t.tx_id = p_tx_id for update;
  if v_tx.id is null then
    perform public.refuse('DKL02', '{"reason": "tse_tx"}'::jsonb, 'no such TSE transaction');
  end if;
  if coalesce(p_state, '') not in ('active', 'unknown', 'signed', 'failed', 'cancelled') then
    perform public.refuse('DKL02', '{"reason": "tse_state"}'::jsonb, 'a TSE transaction is active, ends signed, failed or cancelled, or is unknown');
  end if;
  if coalesce(p_answer ->> 'revision', '0') !~ '^[0-9]{1,9}$' then
    perform public.refuse('DKL02', '{"reason": "tse_revision"}'::jsonb, 'a provider revision is a whole number');
  end if;
  v_rev := coalesce((p_answer ->> 'revision')::int, 0);
  if v_tx.state in ('signed', 'failed', 'cancelled') then
    if v_tx.state = p_state or p_state = 'active' then
      return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', true);
    end if;
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', v_tx.state), 'this TSE transaction is final');
  end if;
  if p_state = 'active' then
    update public.counter_tse_transactions set provider_revision = greatest(provider_revision, v_rev)
     where id = v_tx.id returning * into v_tx;
  elsif p_state = 'signed' then
    update public.counter_tse_transactions set
      state = 'signed',
      provider_revision = greatest(provider_revision, v_rev),
      tx_number = (p_answer ->> 'number')::bigint,
      time_start = to_timestamp((p_answer ->> 'time_start')::double precision),
      time_end = to_timestamp((p_answer ->> 'time_end')::double precision),
      signature_value = p_answer #>> '{signature,value}',
      signature_algorithm = p_answer #>> '{signature,algorithm}',
      signature_counter = (p_answer #>> '{signature,counter}')::bigint,
      public_key = p_answer #>> '{signature,public_key}',
      tss_serial_number = p_answer ->> 'tss_serial_number',
      client_serial_number = p_answer ->> 'client_serial_number',
      qr_code_data = p_answer ->> 'qr_code_data'
     where id = v_tx.id returning * into v_tx;
    update public.counter_tse_outages set ended_at = coalesce(v_tx.time_end, now())
     where workspace_id = p_workspace_id and till_id = v_tx.till_id and ended_at is null;
  elsif p_state = 'failed' then
    select o.id into v_outage from public.counter_tse_outages o
     where o.workspace_id = p_workspace_id and o.till_id = v_tx.till_id and o.ended_at is null;
    if v_outage is null then
      insert into public.counter_tse_outages (workspace_id, till_id, started_at, reason)
      values (p_workspace_id, v_tx.till_id, now(), left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500))
      returning id into v_outage;
    end if;
    update public.counter_tse_transactions set state = 'failed', outage_id = v_outage,
           failure_reason = left(coalesce(nullif(p_answer ->> 'reason', ''), 'unreachable'), 500)
     where id = v_tx.id returning * into v_tx;
  elsif p_state = 'cancelled' then
    update public.counter_tse_transactions set state = 'cancelled', close_reason = coalesce(close_reason, 'cancelled'),
           provider_revision = greatest(provider_revision, v_rev), cancel_answer = coalesce(p_answer, '{}'::jsonb)
     where id = v_tx.id returning * into v_tx;
  else
    update public.counter_tse_transactions set state = 'unknown' where id = v_tx.id returning * into v_tx;
  end if;
  return public.counter_tse_block(v_tx) || jsonb_build_object('replayed', false, 'provider_revision', v_tx.provider_revision);
end;
$fn$;
revoke execute on function public.counter_tse_record_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.counter_tse_record_v1(uuid, uuid, text, jsonb) to service_role;

-- restates 1185: a German sale is final with the outcome of its whole lifecycle -- signed, or failed in an outage --
-- and with no other transaction of it still open; the frozen block says when the start was recorded
create or replace function public.counter_receipts_tse_gate()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_country text;
  v_regime text;
  v_tx public.counter_tse_transactions;
  v_paid jsonb;
  v_outage public.counter_tse_outages;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id;
  v_regime := coalesce(public.setting_value(new.workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_country is distinct from 'DE' or v_regime <> 'register_required' then return new; end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.draft_revision = old.revision
     and t.state in ('signed', 'failed');
  -- what the tenders pay, per payment type, as the transaction signed it
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', new.currency) order by p.payment_type), '[]'::jsonb)
    into v_paid
    from (select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end payment_type, sum(t.amount_minor)::bigint amount
            from public.counter_tenders t where t.workspace_id = new.workspace_id and t.receipt_id = new.id
           group by 1) p;
  -- signed is what is final: the same amounts per payment type and per VAT rate, from the lines as they are now
  if v_tx.id is null or v_tx.signed_data -> 'amounts_per_payment_type' <> v_paid
     or v_tx.signed_data -> 'amounts_per_vat_rate' <> public.counter_tse_vat_amounts(new.workspace_id, new.id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', v_country),
      'a German sale is final once the TSE signed it, or with its outage recorded');
  end if;
  -- a signature is not the whole lifecycle: no other transaction of this sale may still be open
  if exists (select 1 from public.counter_tse_transactions t
              where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.id <> v_tx.id
                and t.state in ('requested', 'unknown') and t.close_reason is null) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_open', 'operation', 'sign_fiscal', 'country', v_country),
      'another TSE transaction of this sale is still open');
  end if;
  -- a failure is the outage procedure until its cutoff: the receipt carries the failure and when the outage started
  if v_tx.state = 'failed' then
    select * into v_outage from public.counter_tse_outages o where o.workspace_id = new.workspace_id and o.id = v_tx.outage_id;
    perform public.counter_tse_outage_require(new.workspace_id, v_outage.till_id);
  end if;
  new.frozen := new.frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx)
    || case when v_outage.id is not null then jsonb_build_object('outage_started_at', v_outage.started_at) else '{}'::jsonb end);
  return new;
end;
$fn$;
revoke execute on function public.counter_receipts_tse_gate() from public, anon, authenticated;

-- restates 1067: the status counts the sales' transactions still open and those waiting for their cancellation
create or replace function public.counter_tse_status_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.counter_tse_connections;
begin
  if not public.has_permission(p_workspace_id, 'manageSites') then
    perform public.refuse('DKN01', null, 'only who manages the sites reads the TSE connection');
  end if;
  select * into v_row from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then
    return jsonb_build_object('connected', false);
  end if;
  return jsonb_build_object(
    'connected', true,
    'provider', v_row.provider,
    'tss_id', v_row.tss_id,
    'environment', v_row.environment,
    'secrets_set', coalesce((select jsonb_agg(k order by k) from jsonb_object_keys(v_row.config) k), '[]'::jsonb),
    'clients', (select count(*) from public.counter_tse_clients c where c.workspace_id = p_workspace_id),
    'open_outages', (select count(*) from public.counter_tse_outages o where o.workspace_id = p_workspace_id and o.ended_at is null),
    'open_transactions', (select count(*) from public.counter_tse_transactions t where t.workspace_id = p_workspace_id
                            and t.state in ('requested', 'unknown') and t.close_reason is null),
    'closing_transactions', (select count(*) from public.counter_tse_transactions t where t.workspace_id = p_workspace_id
                               and t.state in ('requested', 'unknown') and t.close_reason is not null));
end;
$fn$;
revoke execute on function public.counter_tse_status_v1(uuid) from public, anon;
grant execute on function public.counter_tse_status_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1187);
