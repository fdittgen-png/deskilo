-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a column on the bank's lines and on their links, two new internal functions, new keys in the answer of
--  bank_statement_lines_v1, and the command reconcile_bank_line_refund_part_v1; reconcile_bank_line_refund_v1 keeps its
--  arguments. An app of the last release lists each part as a credit note of the part's amount and sends the credit
--  note alone: the one free part of the movement's amount is taken, and where two parts have it the app shows the
--  refusal)
--
-- A credit note is paid back in parts, and a movement out of the bank pays one of them.
--   * bank_statement_lines.refund_id names the recorded part (credit_note_refunds) beside the credit note. It is empty
--     where the refund was recorded without a part, as older records are.
--   * bank_refund_offers answers what a movement can pay back: each confirmed part of its amount that moved money and
--     that no movement holds, and what was paid back before parts were recorded.
--   * reconcile_bank_line_refund_part_v1 takes the part, reconcile_bank_line_refund_v1 the one free part of the amount;
--     both run bank_line_refund_core, and the undo frees that part alone.
--   * The bank entry of a part carries the day and the reference of its own movement (bank_refund_facts).
--
-- Refusals: DKB02 (a part of another credit note, of another amount, kept as credit or waiting for its approval; two
-- free parts of the amount and none named), DKB01 (the part is held by another movement), DKG30 (a request id used
-- for another part).

-- ── the part a movement paid back ───────────────────────────────────────────
-- audience: all row readers (the part of a refund the line paid, read by whoever reads the line)
alter table public.bank_statement_lines
  add column refund_id uuid references public.credit_note_refunds(id) on delete set null;
alter table public.bank_statement_lines
  add constraint bank_statement_lines_refund_out check (refund_id is null or amount_cents < 0);
-- A part is paid by one movement at most; a credit note can be named by one movement per part.
create unique index bank_statement_lines_refund_part_once
  on public.bank_statement_lines (refund_id) where refund_id is not null;
drop index public.bank_statement_lines_refund_once;
create index bank_statement_lines_refund_note
  on public.bank_statement_lines (invoice_id) where invoice_id is not null and amount_cents < 0;

-- audience: all row readers (the part the link was made for, read by whoever reads the link)
alter table public.bank_line_links
  add column refund_id uuid references public.credit_note_refunds(id) on delete set null;
create index bank_line_links_refund on public.bank_line_links (refund_id) where refund_id is not null;

-- A movement that holds a refund recorded as one part names that part from now on.
update public.bank_statement_lines l
   set refund_id = r.id
  from public.credit_note_refunds r
 where l.amount_cents < 0 and l.invoice_id = r.invoice_id and r.workspace_id = l.workspace_id
   and r.status = 'confirmed' and r.way is distinct from 'credit' and r.amount_cents = -l.amount_cents
   and not exists (select 1 from public.credit_note_refunds o
                    where o.invoice_id = r.invoice_id and o.id <> r.id
                      and o.status = 'confirmed' and o.way is distinct from 'credit');
update public.bank_line_links k
   set refund_id = l.refund_id
  from public.bank_statement_lines l
 where k.line_id = l.id and k.kind = 'refund' and k.invoice_id = l.invoice_id and l.refund_id is not null
   and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id);

-- ── what a movement can pay back ────────────────────────────────────────────
-- The refunds of p_amount_cents that no movement holds: one row per recorded part, and one without a part for what a
-- credit note paid back before parts were recorded. A movement that names no part of a credit note whose parts are all
-- recorded paid them together, so none of them is free.
create function public.bank_refund_offers(p_workspace_id uuid, p_currency text, p_amount_cents bigint)
returns table (invoice_id uuid, refund_id uuid, paid_at timestamptz)
language sql stable security definer set search_path = public as $fn$
  with notes as (
    select i.id, x.matched_at,
           x.paid_cents - coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                     where r.invoice_id = i.id and r.status = 'confirmed'), 0) as unrecorded,
           exists (select 1 from public.bank_statement_lines o
                    where o.invoice_id = i.id and o.amount_cents < 0 and o.refund_id is null) as held
      from public.invoices i
      join public.invoice_matches x on x.invoice_id = i.id
     where i.workspace_id = p_workspace_id and i.total_cents < 0 and i.voided_at is null
       and i.currency = p_currency and x.resolution = 'refunded' and x.status = 'confirmed'
  )
  select n.id, r.id, r.paid_at
    from notes n
    join public.credit_note_refunds r on r.invoice_id = n.id
   where r.status = 'confirmed' and r.way is distinct from 'credit' and r.amount_cents = p_amount_cents
     and not (n.held and n.unrecorded = 0)
     and not exists (select 1 from public.bank_statement_lines o where o.refund_id = r.id)
  union all
  select n.id, null::uuid, n.matched_at
    from notes n
   where n.unrecorded = p_amount_cents and n.unrecorded > 0 and not n.held;
$fn$;
revoke execute on function public.bank_refund_offers(uuid, text, bigint) from public, anon, authenticated;

-- ── the bank's facts of a refund ────────────────────────────────────────────
-- restates 1207: 5 of 21 lines change
create or replace function public.bank_line_facts(p_workspace_id uuid, p_invoice_id uuid)
returns jsonb language sql stable set search_path = public as $fn$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and ((l.payment_ledger_id is not null
             and l.payment_ledger_id in (
                   select pay.payment_ledger_id
                     from public.invoice_match_payments pay
                    where pay.workspace_id = p_workspace_id and pay.invoice_id = p_invoice_id))
            -- a movement that paid one part of several says nothing about the credit note as a whole
            or (l.amount_cents < 0 and l.invoice_id = p_invoice_id
                and (l.refund_id is null
                     or -l.amount_cents = (select x.paid_cents - coalesce((select sum(r.amount_cents)
                                                    from public.credit_note_refunds r
                                                   where r.invoice_id = x.invoice_id and r.status = 'confirmed'
                                                     and r.way = 'credit'), 0)
                                             from public.invoice_matches x where x.invoice_id = p_invoice_id))))
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$fn$;
revoke execute on function public.bank_line_facts(uuid, uuid) from public, anon;
grant execute on function public.bank_line_facts(uuid, uuid) to authenticated;

-- The value date and the reference of the movement that paid the part p_refund_id; where no movement names the part,
-- what is known of the credit note as a whole.
create function public.bank_refund_facts(p_workspace_id uuid, p_invoice_id uuid, p_refund_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(
    (select jsonb_build_object('value_date', l.value_date)
            || case when l.reference <> '' then jsonb_build_object('bank_reference', l.reference) else '{}'::jsonb end
       from public.bank_statement_lines l
      where l.workspace_id = p_workspace_id and l.refund_id = p_refund_id),
    -- a movement that holds what was paid before the parts is not this part's
    case when exists (select 1 from public.credit_note_refunds r
                        join public.invoice_matches x on x.invoice_id = r.invoice_id
                       where r.invoice_id = p_invoice_id and r.status = 'confirmed'
                       group by x.paid_cents having x.paid_cents > sum(r.amount_cents)) then '{}'::jsonb
         else public.bank_line_facts(p_workspace_id, p_invoice_id) end);
$fn$;
revoke execute on function public.bank_refund_facts(uuid, uuid, uuid) from public, anon, authenticated;

-- ── the movement pays a part ────────────────────────────────────────────────
-- The movement p_line_id paid back the credit note p_invoice_id: its part p_refund_id, or, where none is named, the one
-- free refund of the movement's amount.
create function public.bank_line_refund_core(p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_part public.credit_note_refunds;
  v_free uuid[];
  v_link uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_links
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    -- a request that named no part is the same request, whichever part it was given
    if v_done.line_id <> p_line_id or v_done.invoice_id is distinct from p_invoice_id
       or (p_refund_id is not null and v_done.refund_id is distinct from p_refund_id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'link_id', v_done.id, 'invoice_id', v_done.invoice_id,
      'refund_id', v_done.refund_id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement paid nothing back' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays back no refund' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- the credit note is locked before its part, in the order in which a part is recorded and approved
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = v_ws for update;
  if v_invoice.id is null or v_invoice.total_cents >= 0 or v_invoice.voided_at is not null then
    raise exception 'unknown credit note' using errcode = 'DKB02';
  end if;
  if v_invoice.currency <> v_line.currency then
    raise exception 'the credit note is in another currency than the movement' using errcode = 'DKB02';
  end if;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id;
  if v_match.invoice_id is null or v_match.resolution is distinct from 'refunded' then
    raise exception 'this credit note was not refunded' using errcode = 'DKB02';
  end if;
  if v_match.status is distinct from 'confirmed' then
    raise exception 'this refund awaits its validation' using errcode = 'DKB02';
  end if;
  if p_refund_id is not null then
    select * into v_part from public.credit_note_refunds
     where id = p_refund_id and invoice_id = v_invoice.id for update;
    if v_part.id is null then
      raise exception 'unknown part of this credit note' using errcode = 'DKB02';
    end if;
    if v_part.status <> 'confirmed' then
      raise exception 'this refund awaits its validation' using errcode = 'DKB02';
    end if;
    if v_part.way is not distinct from 'credit' then
      raise exception 'this part was kept as credit: no money left' using errcode = 'DKB02';
    end if;
    if v_part.amount_cents <> -v_line.amount_cents then
      raise exception 'the refund and the movement differ in amount' using errcode = 'DKB02';
    end if;
  end if;
  select array_agg(o.refund_id) into v_free
    from public.bank_refund_offers(v_ws, v_line.currency, -v_line.amount_cents::bigint) o
   where o.invoice_id = v_invoice.id and (p_refund_id is null or o.refund_id = p_refund_id);
  if v_free is null then
    -- held already, or of another amount than any part
    if p_refund_id is not null or exists (select 1 from public.bank_statement_lines o
         where o.invoice_id = v_invoice.id and o.amount_cents = v_line.amount_cents) then
      raise exception 'this refund was paid by another movement' using errcode = 'DKB01';
    end if;
    raise exception 'the refund and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if cardinality(v_free) > 1 then
    raise exception 'several parts of this credit note have this amount: name the one' using errcode = 'DKB02';
  end if;
  perform 1 from public.credit_note_refunds where id = v_free[1] for update;
  insert into public.bank_line_links (workspace_id, line_id, kind, invoice_id, refund_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'refund', v_invoice.id, v_free[1], p_request_id, v_me)
  returning id into v_link;
  update public.bank_statement_lines
     set invoice_id = v_invoice.id, refund_id = v_free[1], matched_by_member_id = v_me, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'invoice_id', v_invoice.id,
    'refund_id', v_line.refund_id, 'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.bank_line_refund_core(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1207
create or replace function public.reconcile_bank_line_refund_v1(p_line_id uuid, p_invoice_id uuid, p_request_id uuid)
returns jsonb language sql security definer set search_path = public as $fn$
  select public.bank_line_refund_core(p_line_id, p_invoice_id, null, p_request_id);
$fn$;
revoke execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) to authenticated;

-- The same for one recorded part of the credit note, named by the person.
create function public.reconcile_bank_line_refund_part_v1(
  p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if p_refund_id is null then
    raise exception 'name the part of the refund' using errcode = 'DKB02';
  end if;
  return public.bank_line_refund_core(p_line_id, p_invoice_id, p_refund_id, p_request_id);
end;
$fn$;
revoke execute on function public.reconcile_bank_line_refund_part_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_part_v1(uuid, uuid, uuid, uuid) to authenticated;

-- ── the undo, the reader and the books: one anchor each ─────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_new text;
begin
  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid)'::regprocedure),
$a$       set invoice_id = null, matched_by_member_id = null, matched_at = null$a$,
$b$       set invoice_id = null, refund_id = null, matched_by_member_id = null, matched_at = null$b$);
  if v_new is null then raise exception 'bank_line_unlink: anchor not found'; end if;
  execute v_new;

  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure),
$a$                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', x.paid_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.matched_at))
                     order by abs(public.book_local_day(i.workspace_id, x.matched_at) - l.value_date), i.number)
             from public.invoices i
             join public.invoice_matches x on x.invoice_id = i.id
            where i.workspace_id = l.workspace_id and i.total_cents < 0 and i.voided_at is null
              and i.currency = l.currency and x.resolution = 'refunded' and x.status = 'confirmed'
              and x.paid_cents = -l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o
                               where o.invoice_id = i.id and o.amount_cents < 0)), '[]'::jsonb)
        else '[]'::jsonb end,$a$,
$b$                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', -l.amount_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.paid_at))
                     || case when x.refund_id is null then '{}'::jsonb
                             else jsonb_build_object('refund_id', x.refund_id,
                                                     'left_cents', public.credit_note_refund_due_cents(i.id)) end
                     order by abs(public.book_local_day(i.workspace_id, x.paid_at) - l.value_date), i.number,
                              x.paid_at, x.refund_id)
             from public.bank_refund_offers(l.workspace_id, l.currency, -l.amount_cents::bigint) x
             join public.invoices i on i.id = x.invoice_id), '[]'::jsonb)
        else '[]'::jsonb end,
      -- the part of a credit note a movement out paid back, and what stays to pay back on that credit note
      'refund', case when l.amount_cents < 0 and l.invoice_id is not null then
          (select jsonb_build_object(
                    'refund_id', r.id, 'amount_cents', -l.amount_cents,
                    'refunded_on', public.book_local_day(l.workspace_id, coalesce(r.paid_at, x.matched_at)),
                    'left_cents', public.credit_note_refund_due_cents(l.invoice_id))
             from public.invoice_matches x
             left join public.credit_note_refunds r on r.id = l.refund_id
            where x.invoice_id = l.invoice_id) end,$b$);
  if v_new is null then raise exception 'bank_statement_lines_v1: anchor not found'; end if;
  execute v_new;

  v_new := pg_temp.anchor_replace(pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure),
$a$             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part$a$,
$b$             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part,
             -- the movement of the bank that paid this part, not the one that paid another
             public.bank_refund_facts(p_workspace_id, r.invoice_id, r.id) as facts$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$union all select refunds.*, null::jsonb from refunds$a$,
$b$union all select refunds.* from refunds$b$);
  if v_new is null then raise exception 'compute_postings: anchor not found'; end if;
  execute v_new;
end
$patch$;
revoke execute on function public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid) from public, anon, authenticated;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;
grant execute on function public.compute_postings(uuid, uuid, date, date) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1329);
