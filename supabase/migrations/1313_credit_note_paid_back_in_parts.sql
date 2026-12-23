-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- A credit note is paid back in parts: each part has its amount, its day and its way, and a part may be kept as credit
-- for the customer's next invoice instead of being paid out.
--
--   * credit_note_refunds holds one row per paying back. invoice_matches stays the one aggregate per document that every
--     reader uses: its paid_cents is everything given back, the parts kept as credit included.
--   * The books and the declaration of tax on payment date each part by its own day. Every record made before gets one
--     row on the day it had, so nothing booked before changes. A part kept as credit books nothing at the bank, and
--     neither does the part of a later invoice that is paid from that credit: no money moved.
--   * A credit note says why it was issued and where its goods go: back where they came from, to a place that was
--     chosen, or nowhere because the customer keeps them. preview_invoice_credit_note_v1 answers the figures of a credit
--     note before it is issued, by issuing it and taking it back.
--   * A write-off asks for the amount that is still due, credit notes included, and keeps the amount it gave up.
--
-- An app of the last release sends none of the new arguments and gets what it got before.

create table public.credit_note_refunds (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  -- the credit note, and the customer it belongs to
  invoice_id uuid not null references public.invoices(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete cascade,
  amount_cents integer not null check (amount_cents > 0),
  -- the day of the part, kept as noon in the business's timezone
  paid_at timestamptz not null,
  -- credit: kept for the customer's next invoice; null: nobody was asked
  way text check (way in ('cash', 'transfer', 'card', 'other', 'credit')),
  note text not null default '',
  status text not null default 'confirmed' check (status in ('pending', 'confirmed')),
  event_id uuid references public.events(id) on delete set null,
  ledger_id uuid references public.ledger_entries(id) on delete set null,
  by_name text not null default ''
);
select public.ensure_system_columns('credit_note_refunds');
create index credit_note_refunds_invoice_idx on public.credit_note_refunds (invoice_id);
create index credit_note_refunds_event_idx on public.credit_note_refunds (event_id);
create index credit_note_refunds_ledger_idx on public.credit_note_refunds (ledger_id);
create index credit_note_refunds_workspace_idx on public.credit_note_refunds (workspace_id, paid_at);

-- one row per payout made before, at the very moment its match has
insert into public.credit_note_refunds
  (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, note, status, event_id, ledger_id, by_name)
select i.workspace_id, i.id, i.member_id, abs(m.paid_cents), m.matched_at, null, coalesce(m.note, ''),
       case when m.status = 'confirmed' then 'confirmed' else 'pending' end, m.event_id, m.credit_ledger_id,
       coalesce(m.by_name, '')
  from public.invoice_matches m
  join public.invoices i on i.id = m.invoice_id
 where m.resolution = 'refunded' and i.total_cents < 0 and m.paid_cents <> 0;

select public.ensure_table_guards('public.credit_note_refunds', array['issueInvoices', 'viewFinances'], null);
-- read by whoever reads the credit note, its customer included, as its match is
alter policy credit_note_refunds_select on public.credit_note_refunds using (public.may_view_invoice(invoice_id));
revoke insert, update, delete, truncate on public.credit_note_refunds from public, anon, authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('credit_note_refunds', null);
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('credit_note_refunds', 'credit_note_refunds', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- audience: all row readers (whoever reads the credit note reads where its goods go, as it reads its lines)
alter table public.invoices add column credit_goods jsonb;
comment on column public.invoices.credit_goods is
  'Where the goods of a credit note go: {"to": "origin"}, {"to": "place", "location_id": uuid} or {"to": "customer"}. Null: back where they came from.';
-- audience: all row readers (whoever reads the match reads what was paid and when the rest was given up)
alter table public.invoice_matches add column writeoff_cents bigint;
comment on column public.invoice_matches.writeoff_cents is
  'What was still due when the rest was given up. Null on a write-off made before the amount was kept.';

-- ── the parts ────────────────────────────────────────────────────────────

-- The day of a part is a day of the open books, not after today and not before the credit note.
create or replace function public.credit_note_refund_day_check(p_invoice_id uuid, p_day date)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_note public.invoices;
begin
  select * into v_note from public.invoices where id = p_invoice_id;
  if public.book_period_closed(v_note.workspace_id, p_day) then
    raise exception 'this payment is dated inside a closed period of the books: it is booked in the open period'
      using errcode = 'DKB08', detail = jsonb_build_object('day', p_day, 'what', 'payment')::text;
  end if;
  if p_day > public.workspace_today(v_note.workspace_id) then
    raise exception 'the day of a payment is not after today' using errcode = 'DKB02', detail = 'refund_day_future';
  end if;
  if p_day < public.book_local_day(v_note.workspace_id, v_note.issued_at) then
    raise exception 'the day of a payment is not before the credit note' using errcode = 'DKB02', detail = 'refund_day_before';
  end if;
end
$fn$;
revoke execute on function public.credit_note_refund_day_check(uuid, date) from public, anon, authenticated;

-- Every part is asked for its day, and asked again when a waiting part is approved, because its period may have been
-- closed meanwhile.
create or replace function public.credit_note_refund_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op = 'INSERT' or new.paid_at is distinct from old.paid_at or new.amount_cents <> old.amount_cents
     or (new.status = 'confirmed' and old.status <> 'confirmed') then
    perform public.credit_note_refund_day_check(new.invoice_id, public.book_local_day(new.workspace_id, new.paid_at));
  end if;
  return new;
end
$fn$;
revoke execute on function public.credit_note_refund_guard() from public, anon, authenticated;
create trigger credit_note_refund_guard before insert or update on public.credit_note_refunds
  for each row execute function public.credit_note_refund_guard();

-- An assistant's request to pay a credit note back. A day in a closed period is answered as the conflict it is, with its
-- reason, like the other refusals of a payout.
-- restates 0412
create or replace function public.mcp_op_request_refund(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_result jsonb;
begin
  begin
    v_result := public.request_refund(public.mcp_uuid_arg(p_args, 'invoice_id'), left(coalesce(p_args->>'note', ''), 500));
  exception when sqlstate 'DKB08' then
    raise exception '%', sqlerrm using errcode = 'DK409';
  end;
  return public.mcp_invoice_outcome(v_result, jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id')),
    public.mcp_uuid_arg(p_args, 'invoice_id', false), false);
end;
$fn$;
revoke execute on function public.mcp_op_request_refund(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- A part that stands: its ledger entry is written now, money paid out or, for the way credit, a credit for the next
-- invoice, and it counts in the one aggregate of its credit note. The caller holds the lock on the credit note.
create or replace function public.credit_note_refund_apply(p_refund_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_r public.credit_note_refunds;
  v_number text;
begin
  select * into strict v_r from public.credit_note_refunds r where r.id = p_refund_id for update;
  if v_r.ledger_id is null then
    select i.number into v_number from public.invoices i where i.id = v_r.invoice_id;
    -- a credit is explicit: it pays the invoice a person chooses, and is never taken off a monthly invoice by itself
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
    values
      (v_r.workspace_id, v_r.member_id,
       case when v_r.way = 'credit' then 'credit' else 'charge' end,
       case when v_r.way = 'credit' then 'adjustment' else 'refund' end, v_r.amount_cents,
       case when v_r.way = 'credit' then 'Credit note ' else 'Refund ' end || v_number
         || case when v_r.note = '' then '' else ' — ' || v_r.note end,
       to_char(public.book_local_day(v_r.workspace_id, v_r.paid_at), 'YYYY-MM'),
       case when v_r.way = 'credit' then 'explicit' else 'legacy' end)
    returning id into v_r.ledger_id;
  end if;
  update public.credit_note_refunds set status = 'confirmed', ledger_id = v_r.ledger_id where id = v_r.id;
  -- the first part's own match, which waited with it
  update public.invoice_matches m set status = 'confirmed', credit_ledger_id = v_r.ledger_id
   where m.invoice_id = v_r.invoice_id and m.event_id = v_r.event_id;
  if found then return; end if;
  -- a further part is dated now, so the aggregate never moves inside a closed period; with several parts no single
  -- ledger entry says what the aggregate says
  update public.invoice_matches m
     set paid_cents = abs(m.paid_cents) + v_r.amount_cents, matched_at = now(), credit_ledger_id = null,
         note = case when v_r.note = '' then m.note else v_r.note end, by_name = v_r.by_name
   where m.invoice_id = v_r.invoice_id;
  if not found then
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status, event_id, credit_ledger_id, by_name)
    values
      (v_r.workspace_id, v_r.invoice_id, v_r.amount_cents, 'refunded', v_r.note, 'confirmed', v_r.event_id,
       v_r.ledger_id, v_r.by_name);
  end if;
end
$fn$;
revoke execute on function public.credit_note_refund_apply(uuid) from public, anon, authenticated;

-- The decision on a part that waited: approved, it counts, if it may still be paid back; refused, withdrawn or expired,
-- it goes. A part that waits has no ledger entry yet; one from before that has it is left to the release of its match.
create or replace function public.credit_note_refund_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_r public.credit_note_refunds;
  v_note public.invoices;
begin
  select * into v_r from public.credit_note_refunds r where r.event_id = new.id and r.status = 'pending';
  if v_r.id is null then return new; end if;
  if new.status <> 'confirmed' then
    if v_r.ledger_id is not null then return new; end if;
    delete from public.invoice_matches m where m.event_id = new.id and m.status = 'pending';
    delete from public.credit_note_refunds where id = v_r.id;
    return new;
  end if;
  select * into v_note from public.invoices where id = v_r.invoice_id;
  perform 1 from public.invoices i
   where i.id in (v_note.id, v_note.credit_of_invoice_id) order by i.id for update;
  select * into v_note from public.invoices where id = v_r.invoice_id;
  if v_note.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if not exists (select 1 from public.invoice_matches m where m.event_id = new.id)
     and v_r.amount_cents > public.credit_note_refund_due_cents(v_r.invoice_id) then
    raise exception 'more is to be paid back than is still due on this credit note' using errcode = 'DK409';
  end if;
  perform public.credit_note_refund_apply(v_r.id);
  return new;
end
$fn$;
revoke execute on function public.credit_note_refund_decided() from public, anon, authenticated;
drop trigger if exists events_credit_note_refund on public.events;
create trigger events_credit_note_refund after update of status on public.events
  for each row when (new.type = 'invoice_payment' and old.status = 'pending' and new.status is distinct from old.status)
  execute function public.credit_note_refund_decided();

-- The parts go with the aggregate they add up to.
create or replace function public.credit_note_refunds_follow_match()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  delete from public.credit_note_refunds r where r.invoice_id = old.invoice_id;
  return null;
end
$fn$;
revoke execute on function public.credit_note_refunds_follow_match() from public, anon, authenticated;
create trigger credit_note_refunds_follow_match after delete on public.invoice_matches
  for each row when (old.resolution = 'refunded') execute function public.credit_note_refunds_follow_match();

-- What of an invoice's confirmed payments came from a credit note that was kept as credit: no money arrived for it.
-- Zero for a caller who may not read the finances of the business.
create or replace function public.invoice_paid_from_kept_credit_cents(p_invoice_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(p.amount_cents), 0)::bigint
    from public.invoice_match_payments p
    join public.credit_note_refunds r on r.ledger_id = p.payment_ledger_id and r.way = 'credit'
   where p.invoice_id = p_invoice_id
     and public.has_permission(p.workspace_id, 'viewFinances')
     and public.invoice_match_event_status_at(p.event_id, 'infinity') is distinct from 'pending';
$fn$;
revoke execute on function public.invoice_paid_from_kept_credit_cents(uuid) from public, anon;
grant execute on function public.invoice_paid_from_kept_credit_cents(uuid) to authenticated;

-- What a payout of a credit note is refused for, and the amount it pays: p_amount_cents, or all that is still to be paid
-- back. It locks the credited invoice with its credit note, by id: a payment of it, or the payout of another of its
-- credit notes, is counted before or after this one, never beside it.
create or replace function public.credit_note_refund_check(p_invoice_id uuid, p_amount_cents integer, p_day date, p_way text)
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_note public.invoices;
  v_due bigint;
begin
  perform 1 from public.invoices i
   where i.id in (select unnest(array[x.id, x.credit_of_invoice_id]) from public.invoices x where x.id = p_invoice_id)
   order by i.id for update;
  select * into v_note from public.invoices where id = p_invoice_id;
  if v_note.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_note.total_cents >= 0 then
    raise exception 'not a credit note' using errcode = 'DKB02';
  end if;
  v_due := public.credit_note_refund_due_cents(p_invoice_id);
  if exists (select 1 from public.invoice_matches m
              where m.invoice_id = p_invoice_id and (v_due <= 0 or m.status <> 'confirmed' or m.resolution <> 'refunded'))
     or exists (select 1 from public.credit_note_refunds r where r.invoice_id = p_invoice_id and r.status = 'pending') then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  if v_due <= 0 then
    raise exception 'nothing is to be paid back on this credit note' using errcode = 'DKI11';
  end if;
  if p_amount_cents <= 0 then
    raise exception 'the amount to pay back is more than zero' using errcode = 'DKB02', detail = 'refund_amount';
  end if;
  if p_amount_cents > v_due then
    raise exception 'more is to be paid back than is still due on this credit note' using errcode = 'DK409';
  end if;
  if p_way not in ('cash', 'transfer', 'card', 'other', 'credit') then
    raise exception 'unknown way of paying back' using errcode = 'DKB02', detail = 'refund_way';
  end if;
  if p_day is not null then
    perform public.credit_note_refund_day_check(p_invoice_id, p_day);
  end if;
  return coalesce(p_amount_cents, v_due);
end
$fn$;
revoke execute on function public.credit_note_refund_check(uuid, integer, date, text) from public, anon, authenticated;

-- Whether paying p_amount_cents back needs a second person. The limit of the rule counts the whole credit note: what
-- was given back before, kept as credit included, and this part. A request that waits for its decision comes first.
-- Volatile, so it reads what is there after the lock its caller took.
create or replace function public.credit_note_refund_needs_approval(p_invoice_id uuid, p_amount_cents integer)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_ws uuid := (select i.workspace_id from public.invoices i where i.id = p_invoice_id);
begin
  if exists (select 1 from public.events e
              where e.workspace_id = v_ws and e.type = 'refund' and e.status = 'pending'
                and e.payload ->> 'invoice_id' = p_invoice_id::text) then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  return public.validation_requires(v_ws, 'refund', (p_amount_cents
    + coalesce((select abs(m.paid_cents) from public.invoice_matches m where m.invoice_id = p_invoice_id), 0))::integer);
end
$fn$;
revoke execute on function public.credit_note_refund_needs_approval(uuid, integer) from public, anon, authenticated;

-- Pays a credit note back, whole or the part p_amount_cents, on p_day (today when null), the way p_way. The way credit
-- pays nothing out: the part becomes credit for the customer's next invoice. Called once the rule for payouts is
-- satisfied; the rule for payments of invoices may still make the part wait.
create or replace function public.credit_note_refund_pay(p_invoice_id uuid, p_note text, p_amount_cents integer, p_day date, p_way text)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_note text := btrim(coalesce(p_note, ''));
  v_has_policy boolean;
  v_event_id uuid;
  v_refund_id uuid;
  v_amount int;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.issuing_member(v_invoice.workspace_id);
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and vp.event_type = 'invoice_payment');

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_invoice.workspace_id, 'invoice_payment', 'submitted',
     v_actor.id, v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'due_cents', v_invoice.total_cents,
       'paid_cents', v_amount,
       'amount_cents', v_amount,
       'resolution', 'refunded',
       'note', v_note) || jsonb_strip_nulls(jsonb_build_object('day', p_day, 'way', p_way)),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else now() end)
  returning id into v_event_id;

  insert into public.credit_note_refunds
    (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, note, status, event_id, by_name)
  values
    (v_invoice.workspace_id, p_invoice_id, v_invoice.member_id, v_amount,
     coalesce((p_day + time '12:00') at time zone (
       select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = v_invoice.workspace_id), now()),
     p_way, v_note, 'pending', v_event_id, coalesce(v_actor_name, ''))
  returning id into v_refund_id;
  if not v_has_policy then
    perform public.credit_note_refund_apply(v_refund_id);
  elsif p_way is distinct from 'credit'
        and not exists (select 1 from public.invoice_matches where invoice_id = p_invoice_id) then
    -- the first payout waits as a match; a further part, or one kept as credit, waits as its row alone
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status, event_id, by_name)
    values
      (v_invoice.workspace_id, p_invoice_id, v_amount, 'refunded', v_note, 'pending', v_event_id, v_actor_name);
  end if;
end;
$fn$;
revoke execute on function public.credit_note_refund_pay(uuid, text, integer, date, text) from public, anon, authenticated;

-- Pays a credit note back at once. It answers nothing, so where the rule for payouts asks for a second person it is
-- refused, and request_refund makes the request.
drop function if exists public.settle_credit_invoice(uuid, text);
create function public.settle_credit_invoice(p_invoice_id uuid, p_note text default '', p_amount_cents integer default null,
                                             p_day date default null, p_way text default null)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid := (select i.workspace_id from public.invoices i where i.id = p_invoice_id);
  v_amount int;
begin
  perform public.issuing_member(v_ws);
  -- two statements: the check takes the lock, and the rule then counts what stands under it
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  if public.credit_note_refund_needs_approval(p_invoice_id, v_amount) then
    raise exception 'this payout waits for a second person' using errcode = 'DKI01', detail = 'approval_required';
  end if;
  perform public.credit_note_refund_pay(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
end;
$fn$;
revoke execute on function public.settle_credit_invoice(uuid, text, integer, date, text) from public, anon;
grant execute on function public.settle_credit_invoice(uuid, text, integer, date, text) to authenticated;

-- Pays a credit note back, or asks for the approval the business's rule wants first. The answer says which.
drop function if exists public.request_refund(uuid, text);
create function public.request_refund(p_invoice_id uuid, p_note text default '', p_amount_cents integer default null,
                                      p_day date default null, p_way text default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb; v_amount int;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to refund' using errcode = 'DKN01'; end if;
  -- The payout below pays the amount the rule was asked about: the check holds the invoice and its credit note.
  v_amount := public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way);
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', v_amount, 'note', left(coalesce(p_note, ''), 300))
    || jsonb_strip_nulls(jsonb_build_object('part_cents', p_amount_cents, 'day', p_day, 'way', p_way));
  if public.credit_note_refund_needs_approval(p_invoice_id, v_amount) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'refund', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.credit_note_refund_pay(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
  perform public.record_applied_event(v_inv.workspace_id, 'refund', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $fn$;
revoke execute on function public.request_refund(uuid, text, integer, date, text) from public, anon;
grant execute on function public.request_refund(uuid, text, integer, date, text) to authenticated;

-- One command under a request id: asked again it answers what it did. p_part holds what a payout may name besides its
-- text (amount_cents, day, way); it belongs to the digest only when something is given, so an older receipt still fits.
drop function if exists public.financial_subject_command_v1(text, uuid, uuid, text);
create function public.financial_subject_command_v1(p_kind text, p_invoice_id uuid, p_request_id uuid, p_text text, p_part jsonb default null)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_actor public.members;
  v_digest text;
  v_old public.financial_command_receipts;
  v_res jsonb;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then
    raise exception 'not allowed to issue invoices' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKB02'; end if;
  v_digest := encode(sha256(convert_to((jsonb_build_object(
    'kind', p_kind, 'invoice_id', p_invoice_id, 'text', coalesce(p_text, '')
  ) || case when p_part is null then '{}'::jsonb else jsonb_build_object('part', p_part) end)::text, 'UTF8')), 'hex');

  perform pg_advisory_xact_lock(hashtextextended(
    'financial_command:' || v_inv.workspace_id::text || ':' || v_actor.id::text
      || ':' || p_request_id::text, 0));
  select * into v_old from public.financial_command_receipts r
   where r.workspace_id = v_inv.workspace_id
     and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if found then
    if v_old.command_kind <> p_kind or v_old.payload_digest <> v_digest then
      raise exception 'request conflict: this request id was used for another command' using errcode = 'DKG30';
    end if;
    if v_old.state = 'applied' then
      return jsonb_build_object('pending', false, 'replayed', true);
    end if;
    return jsonb_build_object('pending', true, 'event_id', v_old.event_id, 'replayed', true);
  end if;

  if p_kind = 'invoice_void' then
    v_res := public.request_invoice_void(p_invoice_id, coalesce(p_text, ''));
  else
    v_res := public.request_refund(p_invoice_id, coalesce(p_text, ''), (p_part ->> 'amount_cents')::integer,
      (p_part ->> 'day')::date, p_part ->> 'way');
  end if;
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state,
     event_id, subject_invoice_id)
  values (v_inv.workspace_id, v_actor.id, p_request_id, p_kind, v_digest,
    case when (v_res->>'pending')::boolean then 'pending' else 'applied' end,
    case when (v_res->>'pending')::boolean then (v_res->>'event_id')::uuid end,
    p_invoice_id);
  return v_res;
end;
$function$;
revoke execute on function public.financial_subject_command_v1(text, uuid, uuid, text, jsonb) from public, anon, authenticated;

-- Pays a credit note back once per request id: whole or p_amount_cents of it, on p_day, the way p_way.
drop function if exists public.request_refund_v1(uuid, uuid, text);
create function public.request_refund_v1(p_invoice_id uuid, p_request_id uuid, p_note text default '',
                                         p_amount_cents integer default null, p_day date default null, p_way text default null)
returns jsonb language sql security definer set search_path = public as $fn$
  select public.financial_subject_command_v1('refund', p_invoice_id, p_request_id, p_note,
    nullif(jsonb_strip_nulls(jsonb_build_object('amount_cents', p_amount_cents, 'day', p_day, 'way', p_way)), '{}'::jsonb));
$fn$;
revoke execute on function public.request_refund_v1(uuid, uuid, text, integer, date, text) from public, anon;
grant execute on function public.request_refund_v1(uuid, uuid, text, integer, date, text) to authenticated;

-- ── the amount given up ──────────────────────────────────────────────────

-- Keeps what is still due at the moment the rest is given up, so the books write off that and nothing else.
create or replace function public.invoice_match_writeoff_amount()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  new.writeoff_cents := public.invoice_still_due_cents(new.invoice_id);
  return new;
end
$fn$;
revoke execute on function public.invoice_match_writeoff_amount() from public, anon, authenticated;
create trigger invoice_match_writeoff_amount before update on public.invoice_matches
  for each row when (old.writeoff_at is null and new.writeoff_at is not null and new.resolution <> 'refunded')
  execute function public.invoice_match_writeoff_amount();

-- ── functions that change at one place ───────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the approval of a payout pays the part, the day and the way that were asked for, and never more than was approved
  v_def := pg_get_functiondef('public.apply_validated_decision_0181()'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$perform public.settle_credit_invoice((new.payload->>'invoice_id')::uuid, coalesce(new.payload->>'note', ''));$o$,
    $n$-- the check locks the credit note, so the sum before and the sum after differ by this payout alone
      perform public.credit_note_refund_check((new.payload->>'invoice_id')::uuid, (new.payload->>'part_cents')::integer,
        (new.payload->>'day')::date, new.payload->>'way');
      v_term := to_jsonb(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                    where r.invoice_id = (new.payload->>'invoice_id')::uuid), 0));
      perform public.credit_note_refund_pay((new.payload->>'invoice_id')::uuid, coalesce(new.payload->>'note', ''),
        (new.payload->>'part_cents')::integer, (new.payload->>'day')::date, new.payload->>'way');$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$if exists (select 1 from public.invoice_matches m$o$,
    $n$if exists (select 1 from public.credit_note_refunds m$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$and m.paid_cents > (new.payload->>'amount_cents')::bigint) then$o$,
    $n$having sum(m.amount_cents) - v_term::text::bigint > (new.payload->>'amount_cents')::bigint) then$n$);
  if v_def is null then
    raise exception 'an anchor of apply_validated_decision_0181 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- a write-off gives up what is still due, credit notes included
  v_def := pg_get_functiondef('public.request_invoice_writeoff(uuid, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if exists (select 1 from public.events$o$,
    $n$  if public.invoice_still_due_cents(p_invoice_id) <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKI06';
  end if;
  if exists (select 1 from public.events$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_invoice.total_cents - v_match.paid_cents$o$,
    $n$public.invoice_still_due_cents(p_invoice_id)$n$);
  if v_def is null then
    raise exception 'an anchor of request_invoice_writeoff is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- a movement of the bank pays back the money that went out, not what was kept as credit
  v_def := pg_get_functiondef('public.reconcile_bank_line_refund_v1(uuid, uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$if v_match.paid_cents <> -v_line.amount_cents then$o$,
    $n$if v_match.paid_cents - coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
       where r.invoice_id = v_invoice.id and r.status = 'confirmed' and r.way = 'credit'), 0) <> -v_line.amount_cents then$n$);
  if v_def is null then
    raise exception 'an anchor of reconcile_bank_line_refund_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the export dates each part of a payout by its own day, and tells money from a kept credit in what was paid
  v_def := pg_get_functiondef('public.accounting_source_snapshot_v1(uuid, date, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  ), led as ($o$,
    $n$  ), ref as (
    -- the parts in which the in-scope credit notes were paid back, each with its day, its way and when it was recorded:
    -- the export numbers them in that order
    select r.id, r.invoice_id, r.amount_cents, r.paid_at, r.way, r.created_datetime
      from public.credit_note_refunds r
     where r.workspace_id = p_workspace_id and r.status = 'confirmed'
       and r.invoice_id in (select id from inv)
  ), led as ($n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$+ (select count(*) from ins) as mat_n$o$,
    $n$+ (select count(*) from ins) + (select count(*) from ref) as mat_n$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$          'ledger', coalesce((select jsonb_agg(to_jsonb(l) order by l.id) from led l), '[]'::jsonb),$o$,
    $n$          'credit_note_refunds', coalesce((select jsonb_agg(to_jsonb(r) order by r.paid_at, r.id) from ref r), '[]'::jsonb),
          'ledger', coalesce((select jsonb_agg(to_jsonb(l) order by l.id) from led l), '[]'::jsonb),$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$jsonb_agg(to_jsonb(m) || public.bank_line_facts(p_workspace_id, m.invoice_id)$o$,
    $n$jsonb_agg(to_jsonb(m) || jsonb_strip_nulls(jsonb_build_object(
                                                     'kept_credit_cents', nullif(public.invoice_paid_from_kept_credit_cents(m.invoice_id), 0)))
                                                || public.bank_line_facts(p_workspace_id, m.invoice_id)$n$);
  if v_def is null then
    raise exception 'an anchor of accounting_source_snapshot_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the tax of a credit note under payment on receipt falls due with each part paid back
  v_def := pg_get_functiondef('public.vat_return_amounts(uuid, date, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$from public.invoice_match_payments p$o$,
    $n$from (select x.invoice_id, x.matched_at, x.amount_cents, x.id from public.invoice_match_payments x
                 where x.invoice_id = inv.id
                union all
                select r.invoice_id, r.paid_at, r.amount_cents, r.id from public.credit_note_refunds r
                 where r.invoice_id = inv.id and r.status = 'confirmed') p$n$);
  if v_def is null then
    raise exception 'an anchor of vat_return_amounts is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the bank gets one entry per part paid back, on its day; a part kept as credit moves no money, neither here nor when
  -- it pays a later invoice; a write-off books the amount that was given up
  v_def := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$then -x.paid_cents else x.paid_cents end)::bigint as paid,$o$,
    $n$then -x.paid_cents else x.paid_cents end)::bigint as paid,
             (case when x.resolution = 'refunded' and inv.total_cents < 0
                   then least(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                         where r.invoice_id = inv.id and r.status = 'confirmed'), 0) - abs(x.paid_cents), 0)
                   else x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id) end)::bigint as bank,
             x.writeoff_cents,$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    ), alloc as (
      select src.id,$o$,
    $n$    ), refunds as (
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, -r.amount_cents::bigint as paid,
             -r.amount_cents::bigint as bank, null::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, '[]'::jsonb as clearing,
             -- numbered as they were recorded, so a later part with an earlier day leaves the others their numbers
             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part
        from public.credit_note_refunds r
        join public.invoices inv on inv.id = r.invoice_id
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed' and x.resolution = 'refunded'
       where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit'
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id,$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$                      0)::bigint as paid,
             x.matched_at,$o$,
    $n$                      0)::bigint as paid,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - public.invoice_paid_from_kept_credit_cents(st.id) - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as bank, null::bigint as writeoff_cents,
             x.matched_at,$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$select * from own union all select * from alloc where paid > 0$o$,
    $n$select own.*, 1::bigint as part from own union all select * from refunds
    union all select alloc.*, 1::bigint from alloc where paid > 0$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$between p_from and p_to and m.paid <> 0 then$o$,
    $n$between p_from and p_to and m.bank <> 0 then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$case when m.paid < 0 then 'refund' else 'receipt' end$o$,
    $n$case when m.bank < 0 then 'refund' else 'receipt' end$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.provider_clearing_lines(p_issuer_site_id, v_day, m.paid, m.clearing)$o$,
    $n$public.provider_clearing_lines(p_issuer_site_id, v_day, m.bank, m.clearing)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.paid, false)));$o$,
    $n$public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false)));
      -- a further part says which one it is; every other entry stays as it was
      if m.part > 1 then
        v_postings := jsonb_set(v_postings, '{-1,part}', to_jsonb(m.part));
      end if;$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_rest := m.total_cents - m.paid;$o$,
    $n$v_rest := coalesce(m.writeoff_cents, m.total_cents - m.paid);$n$);
  if v_def is null then
    raise exception 'an anchor of compute_postings is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- goods the customer keeps move nothing and are left out of what may come back later; goods sent to a place go there
  v_def := pg_get_functiondef('public.invoice_credit_goods_return(uuid, uuid, uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then$o$,
    $n$  if v_credit.credit_goods ->> 'to' = 'customer'
     or not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null$o$,
    $n$and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and ci.credit_goods ->> 'to' is distinct from 'customer'$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'to', m.from_location_id,$o$,
    $n$'to', coalesce((v_credit.credit_goods ->> 'location_id')::uuid, m.from_location_id),$n$);
  if v_def is null then
    raise exception 'an anchor of invoice_credit_goods_return is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
  -- the check of a period counts a credit note as used up part by part, each from the moment it stood; what is kept as
  -- credit is a credit, not money received
  v_def := pg_get_functiondef('public.period_check_moves(uuid, timestamptz, timestamptz)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$           exists (select 1 from public.ledger_entries l where l.id = m.credit_ledger_id) as has_payout,
$o$, '');
  v_def := pg_temp.anchor_replace(v_def,
    $o$m.at, case when m.resolution = 'refunded' then least(abs(m.paid), -m.total) else -m.total end
                from matches m where m.total < 0 and (m.resolution <> 'refunded' or m.has_payout)$o$,
    $n$m.at, -m.total from matches m where m.total < 0 and m.resolution <> 'refunded'
    union all select r.invoice_id, 'refunded', coalesce(e.decided_at, r.paid_at), least(r.amount_cents, -d.total)
                from public.credit_note_refunds r join docs d on d.id = r.invoice_id left join public.events e on e.id = r.event_id
               where r.workspace_id = p_workspace_id and r.status = 'confirmed' and d.total < 0
                 and exists (select 1 from public.ledger_entries l where l.id = r.ledger_id)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$case when m.id in (select b.kept_id from backed b) then$o$,
    $n$case when m.id in (select b.kept_id from backed b)
                        or exists (select 1 from public.credit_note_refunds r where r.ledger_id = m.id and r.way = 'credit') then$n$);
  if v_def is null then
    raise exception 'an anchor of period_check_moves is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- and asks for the export of the day each part is booked on, changed when the part was decided
  v_def := pg_get_functiondef('public.period_check_exports(uuid, uuid, date, date, text, datemultirange)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    -- the match: a payout of a credit note has no part of its own
$o$, $n$    select d.id, public.posting_day(r.paid_at, p_tz, p_utc_days), greatest(r.paid_at, e.decided_at)
      from public.credit_note_refunds r join docs d on d.id = r.invoice_id left join public.events e on e.id = r.event_id
     where r.workspace_id = p_workspace_id and r.status = 'confirmed'
    union all
$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$where m.workspace_id = p_workspace_id and m.status = 'confirmed'$o$,
    $n$where m.workspace_id = p_workspace_id and m.status = 'confirmed'
       and m.resolution is distinct from 'refunded'$n$);
  if v_def is null then
    raise exception 'an anchor of period_check_exports is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- Issues the credit note of some quantities of an invoice's lines. It keeps its reason beside its parties, where a
-- corrected invoice keeps its own, so the signature covers it, and where its goods go.
drop function if exists public.invoice_credit_note_lines_core(uuid, uuid, uuid, jsonb, public.members);
-- restates 1276: 25 of 221 lines change
create or replace function public.invoice_credit_note_lines_core(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb, p_actor members, p_reason text DEFAULT NULL::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_id uuid;
  v_number text;
  v_inv public.invoices;
  v_ws public.workspaces;
  v_missing text[] := '{}';
  v_seen text[] := '{}';
  v_idx integer := 0;
  v_req jsonb;
  v_orig jsonb;
  v_line text;
  v_qty numeric;
  v_orig_qty numeric;
  v_before numeric;
  v_out jsonb;
  v_new jsonb;
  v_prev record;
  v_net bigint;
  v_tax bigint;
  v_gross bigint;
  v_lines jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_today date;
  v_signature text;
  v_issued timestamptz := now();
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
begin
  v_digest := encode(sha256(convert_to((jsonb_build_object(
    'invoice_id', p_invoice_id, 'lines', coalesce(p_lines, 'null'::jsonb))
    || jsonb_strip_nulls(jsonb_build_object('reason', nullif(btrim(p_reason), ''), 'goods', p_goods)))::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if v_inv.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  if p_goods is not null then
    if coalesce(p_goods ->> 'to', '') not in ('origin', 'place', 'customer') then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods';
    end if;
    if p_goods ->> 'to' = 'place' and not exists (
         select 1 from public.stock_locations l
          where l.workspace_id = p_workspace_id and l.id::text = lower(p_goods ->> 'location_id') and l.active
            and not public.stock_place_is_virtual(l.id)) then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_place';
    end if;
    p_goods := jsonb_strip_nulls(jsonb_build_object('to', p_goods ->> 'to',
      'location_id', case when p_goods ->> 'to' = 'place' then lower(p_goods ->> 'location_id') end));
  end if;
  p_reason := nullif(btrim(p_reason), '');
  if char_length(p_reason) > 300 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'reason_too_long';
  end if;
  if p_reason is not null then
    v_inv.parties := coalesce(v_inv.parties, '{}'::jsonb) || jsonb_build_object('correction_reason', p_reason);
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) > 100 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines_too_many';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''), v_ws.country_code, '');

  for v_req in select e from jsonb_array_elements(p_lines) e loop
    v_idx := v_idx + 1;
    v_line := case when jsonb_typeof(v_req) = 'object' then v_req ->> 'line_id' end;
    select l into v_orig from jsonb_array_elements(v_inv.lines) l where l #>> '{commercial,line_id}' = v_line;
    if v_orig is null or v_line = any (v_seen) then
      v_missing := v_missing || ('line_' || v_idx || '_unknown');
      continue;
    end if;
    v_seen := v_seen || v_line;
    if coalesce(btrim(v_req ->> 'quantity'), '') !~ v_dec or (v_req ->> 'quantity')::numeric <= 0 then
      v_missing := v_missing || ('line_' || v_idx || '_quantity');
      continue;
    end if;
    v_qty := (v_req ->> 'quantity')::numeric;
    v_orig_qty := (v_orig #>> '{commercial,quantity}')::numeric;
    -- what the live credit notes of this invoice took from the line before, quantity and amounts
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) as qty,
           coalesce(sum((cl #>> '{commercial,amounts,net_minor}')::bigint), 0) as net,
           coalesce(sum((cl #>> '{commercial,amounts,tax_minor}')::bigint), 0) as tax,
           coalesce(sum((cl #>> '{commercial,amounts,gross_minor}')::bigint), 0) as gross
      into v_prev
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and cl #>> '{commercial,credits_line_id}' = v_line;
    v_before := v_prev.qty;
    if v_qty > v_orig_qty - v_before then
      v_missing := v_missing || ('line_' || v_idx || '_quantity_over');
      continue;
    end if;
    if v_qty = v_orig_qty - v_before then
      -- the last of the line: exactly what is left of its amounts (the credits are negative)
      v_net := (v_orig #>> '{commercial,amounts,net_minor}')::bigint + v_prev.net;
      v_tax := (v_orig #>> '{commercial,amounts,tax_minor}')::bigint + v_prev.tax;
      v_gross := (v_orig #>> '{commercial,amounts,gross_minor}')::bigint + v_prev.gross;
    else
      -- the same line rule as the issue, at the credited quantity, with the invoice's price, basis, rate and category
      v_out := public.standalone_invoice_line_v1(jsonb_build_object(
          'description', v_orig ->> 'label',
          'quantity', trim_scale(v_qty)::text,
          'unit_price', v_orig #>> '{commercial,unit_price,amount}',
          'base_quantity', v_orig #>> '{commercial,unit_price,base_quantity}',
          'basis', v_orig #>> '{commercial,unit_price,basis}',
          'supply', case when v_orig ->> 'supply' = 'property' then 'property' else 'general' end,
          'unit', v_orig #> '{commercial,unit}',
          'line_id', v_line),
        v_idx, v_inv.currency, (v_orig ->> 'vat_percent')::numeric, v_orig ->> 'vat_category',
        (v_orig #>> '{commercial,tax_facts,tax_point}')::date);
      if jsonb_array_length(v_out -> 'missing') > 0 then
        v_missing := v_missing || ('line_' || v_idx || '_quantity');
        continue;
      end if;
      v_net := (v_out #>> '{line,commercial,amounts,net_minor}')::bigint;
      v_tax := (v_out #>> '{line,commercial,amounts,tax_minor}')::bigint;
      v_gross := (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
    end if;
    -- the credit line: the invoice's line at the credited quantity, negated, naming the line it credits
    v_new := v_orig
      || jsonb_build_object('amount_cents', -v_gross)
      || jsonb_build_object('commercial', (v_orig -> 'commercial')
           || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || v_line)::uuid,
                'credits_line_id', v_line,
                'quantity', trim_scale(v_qty)::text,
                'amounts', (v_orig #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-v_net)::text, 'tax_minor', (-v_tax)::text, 'gross_minor', (-v_gross)::text)));
    v_lines := v_lines || jsonb_build_array(v_new);
    v_total := v_total - v_gross;
  end loop;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))
         || coalesce((select jsonb_build_object('exemption_reason', t ->> 'exemption_reason')
                        from jsonb_array_elements(v_inv.vat_totals) t
                       where (t ->> 'percent')::numeric = g.pct and t ->> 'category' = g.cat
                         and coalesce(t ->> 'exemption_reason', '') <> '' limit 1), '{}'::jsonb)
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- no profile behind the acting record (a guest's purchase): the business's name as the corrected invoice froze it
  if not found then
    v_issuer_name := v_inv.workspace_name;
  end if;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_today := public.workspace_today(p_workspace_id);
  -- #4162: each credit line's legacy label states its own measure, in the credit note's own frozen locale (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, v_total::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at, credit_goods)
  values
    (v_id, p_workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_lines, v_total::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, v_today, p_invoice_id, v_issued, p_goods);

  perform public.invoice_credit_goods_return(p_workspace_id, p_actor.id, p_invoice_id, v_id);

  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end;
$function$;
revoke execute on function public.invoice_credit_note_lines_core(uuid, uuid, uuid, jsonb, public.members, text, jsonb)
  from public, anon, authenticated;

-- Credits quantities of an invoice's lines, once per request id. p_reason: damaged, wrong_item, price_agreed_later or a
-- person's own words. p_goods: {"to": "origin" | "place" | "customer", "location_id": uuid}; null is origin.
drop function if exists public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb);
create function public.issue_invoice_credit_note_v1(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb,
                                                    p_reason text default null, p_goods jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  if p_request_id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'request_id_required';
  end if;
  return public.invoice_credit_note_lines_core(p_workspace_id, p_invoice_id, p_request_id, p_lines, v_actor, p_reason, p_goods);
end
$fn$;
revoke execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb, text, jsonb) from public, anon;
grant execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb, text, jsonb) to authenticated;

-- The figures of a credit note before it is issued. The credit note is issued by the one function that issues them,
-- read, and taken back: the sub-block ends with an error of its own, which undoes its number, its stock and its receipt.
-- Any other error is a refusal and goes on to the caller, also one of the same code that something inside raised.
create function public.preview_invoice_credit_note_v1(p_workspace_id uuid, p_invoice_id uuid, p_lines jsonb, p_goods jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_note_id uuid;
  v_out jsonb;
  -- true from the moment the figures are read: what ends the sub-block then is its own error
  v_read boolean := false;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  begin
    v_note_id := (public.invoice_credit_note_lines_core(p_workspace_id, p_invoice_id, gen_random_uuid(), p_lines, v_actor,
                                                        null, p_goods) ->> 'invoice_id')::uuid;
    with origins as (
      -- where the goods of the credited lines were sold from
      select distinct l.id, l.name, l.code
        from public.invoices c
        cross join lateral jsonb_array_elements(c.lines) cl
        join public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
          on sm.invoice_line_id::text = cl #>> '{commercial,credits_line_id}'
        join public.stock_movements x on x.workspace_id = p_workspace_id and x.id = sm.movement_id
        join public.stock_locations l on l.id = x.from_location_id
       where c.id = v_note_id and cl ->> 'supply' = 'goods'
    )
    select jsonb_build_object(
             'net_cents', -t.net, 'vat_cents', -t.vat, 'total_cents', -c.total_cents, 'currency', c.currency,
             'still_due_cents', public.invoice_still_due_cents(p_invoice_id),
             'refund_due_cents', public.credit_note_refund_due_cents(v_note_id),
             'has_goods', exists (select 1 from origins),
             'goods_places', coalesce((select jsonb_agg(jsonb_build_object('id', o.id,
                               'name', coalesce(nullif(o.name, ''), o.code)) order by o.name, o.code) from origins o), '[]'::jsonb))
      into strict v_out
      from public.invoices c
      cross join lateral (select coalesce(sum((e ->> 'net_cents')::bigint), 0) as net, coalesce(sum((e ->> 'vat_cents')::bigint), 0) as vat
                            from jsonb_array_elements(c.vat_totals) e) t
     where c.id = v_note_id;
    v_read := true;
    raise exception 'preview' using errcode = 'DKGZZ';
  exception when sqlstate 'DKGZZ' then
    if not v_read then raise; end if;
  end;
  return v_out;
end
$fn$;
revoke execute on function public.preview_invoice_credit_note_v1(uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.preview_invoice_credit_note_v1(uuid, uuid, jsonb, jsonb) to authenticated;

select public.set_deskilo_schema_version(1313);
