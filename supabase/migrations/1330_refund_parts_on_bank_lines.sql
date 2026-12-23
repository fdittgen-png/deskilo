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
-- free refund of the movement's amount. Its two callers check first who asks; p_actor is the member they found.
create function public.bank_line_refund_core(
  p_actor uuid, p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_part public.credit_note_refunds;
  v_free uuid[];
  v_link uuid;
begin
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_ws := v_line.workspace_id;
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
  values (v_ws, p_line_id, 'refund', v_invoice.id, v_free[1], p_request_id, p_actor)
  returning id into v_link;
  update public.bank_statement_lines
     set invoice_id = v_invoice.id, refund_id = v_free[1], matched_by_member_id = p_actor, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'invoice_id', v_invoice.id,
    'refund_id', v_line.refund_id, 'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.bank_line_refund_core(uuid, uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1207
create or replace function public.reconcile_bank_line_refund_v1(p_line_id uuid, p_invoice_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  return public.bank_line_refund_core(
    public.bank_import_actor(v_ws, 'recordOutgoingPayments'), p_line_id, p_invoice_id, null, p_request_id);
end;
$fn$;
revoke execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) to authenticated;

-- The same for one recorded part of the credit note, named by the person.
create function public.reconcile_bank_line_refund_part_v1(
  p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_refund_id is null then
    raise exception 'name the part of the refund' using errcode = 'DKB02';
  end if;
  return public.bank_line_refund_core(v_me, p_line_id, p_invoice_id, p_refund_id, p_request_id);
end;
$fn$;
revoke execute on function public.reconcile_bank_line_refund_part_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_part_v1(uuid, uuid, uuid, uuid) to authenticated;

-- ── the undo and the reader: one anchor each ─────────────────────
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
  if v_new is null then
    raise exception 'bank_line_unlink is not the function this patch was written for' using errcode = 'P0001';
  end if;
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
  if v_new is null then
    raise exception 'bank_statement_lines_v1 is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;
revoke execute on function public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid) from public, anon, authenticated;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

-- ── the books: each part of a refund on its own movement ────────────────────
-- restates 1298: 4 of 476 lines change
create or replace function public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_postings jsonb := '[]'::jsonb;
  v_blockers jsonb := '{}'::jsonb;
  i record;
  m record;
  t record;
  v_lines jsonb;
  v_gross bigint;
  v_paid bigint;
  v_spent bigint;
  v_day date;
  v_rest bigint;
  v_left bigint;
  v_part bigint;
  v_tax bigint;
  v_n int;
  v_k int;
  d record;
  pl record;
  pay record;
  v_sign int;
  v_net bigint;
  v_rec bigint;
  v_grp text;
  v_default boolean;
  v_unqualified boolean;
  v_tz text;
  v_points jsonb;
  v_deferred uuid[];
  v_vat_role text;
  rel record;
  v_space text;
  v_converted jsonb;
  v_entry record;
  v_fx public.document_exchange_rates;
  -- the days of the periods closed while the books counted in UTC
  v_utc_days datemultirange;
  -- the days on which documents without a site have no issuer
  v_unissued datemultirange := '{}';
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select s.country_code, s.is_default into v_country, v_default from public.sites s
   where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
  if not found then raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown'; end if;

  -- A document that names no site is the default site's. It has no issuer
  -- where the business has no default site, and in a period that was closed
  -- and exported while it had none. Such documents are computed as if this
  -- issuer answered for them, then taken out again and named (below), so
  -- the rules that find them are written once.
  if v_default then
    select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_unissued
      from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.issuer_missing and bp.reopened_at is null;
  elsif (public.default_site(p_workspace_id)).id is null then
    v_default := true;
    v_unissued := '{(,)}';
  end if;

  -- ── the tax points (0521) ─────────────────────────────────────────────
  -- The declaration's own engine (`vat_return_amounts`, 0402) dates the
  -- output tax of every invoice. Tax not exactly due on the invoice day
  -- waits on `vat_pending` and is released to `vat_output:<group>` on each
  -- tax point, as the FEC does it (`fec_writer.dart`).
  select coalesce(nullif(w.timezone, ''), 'UTC'), w.currency_code into v_tz, v_space
    from public.workspaces w where w.id = p_workspace_id;
  -- Reopened periods count too: their documents may not slip into a period
  -- closed since then.
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.invoice_id, 'on', a.tax_point, 'percent', a.percent,
                                               'category', a.category, 'vat', a.gross_cents - a.net_cents)), '[]'::jsonb)
    into v_points
    from public.vat_return_amounts(p_workspace_id, '1900-01-01', '9999-12-31') a;
  with pts as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat
      from jsonb_array_elements(v_points) e
  ), docs as (
    select inv.id, (inv.issued_at at time zone v_tz)::date as issued,
           coalesce((select sum((e ->> 'vat_cents')::bigint)
                       from jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) e), 0) as vat
      from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
  )
  select coalesce(array_agg(docs.id), '{}') into v_deferred
    from docs
   where docs.vat <> 0
     and (exists (select 1 from pts where pts.id = docs.id and pts.vat <> 0 and pts.d <> docs.issued)
          or coalesce((select sum(pts.vat) from pts where pts.id = docs.id and pts.d = docs.issued), 0) <> docs.vat);

  -- ── the documents of the period ───────────────────────────────────────
  for i in
    select inv.* from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null
       and coalesce(inv.kind, '') <> 'settlement'
       and public.posting_day(inv.issued_at, v_tz, v_utc_days) between p_from and p_to
     order by inv.issued_at, inv.number
  loop
    v_day := public.posting_day(i.issued_at, v_tz, v_utc_days);
    v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                           from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) e), i.total_cents);
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then v_gross := i.total_cents; end if;
    select coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'payment'), 0),
           coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'expense'), 0)
      into v_paid, v_spent
      from jsonb_array_elements(coalesce(i.lines, '[]'::jsonb)) l
     where coalesce((l ->> 'vat_percent')::numeric, 0) = 0 and (l ->> 'amount_cents')::bigint < 0;
    if v_gross - v_paid - v_spent <> i.total_cents then
      v_blockers := v_blockers || jsonb_build_object('unbalanced:' || i.number,
        jsonb_build_object('block', 'unbalanced', 'subject', i.number));
      continue;
    end if;
    v_lines := public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_gross, true);
    for t in
      select (e ->> 'net_cents')::bigint as net, (e ->> 'vat_cents')::bigint as vat,
             (e ->> 'percent')::numeric as percent, coalesce(e ->> 'category', 'S') as category,
             nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                              coalesce(e ->> 'category', 'S'), v_day), '') as grp
        from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
       order by n
    loop
      v_vat_role := case when i.id = any(v_deferred) then 'vat_pending' else 'vat_output' end;
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, t.grp, t.net, t.vat, v_vat_role,
        public.posting_goods_part(i.lines, t.percent, t.category));
    end loop;
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then
      v_lines := v_lines || public.posting_sale_lines(p_issuer_site_id, v_day, null, i.total_cents, 0, 'vat_output',
        public.posting_goods_part(i.lines, null, null));
    end if;
    v_postings := v_postings || public.posting_entry('sales',
      case when i.total_cents < 0 then 'credit_note' else 'invoice' end, v_day, i.id, i.number, i.currency, v_lines);
    if v_paid <> 0 then
      v_postings := v_postings || public.posting_entry('bank', 'receipt', v_day, i.id, i.number, i.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, v_day, v_paid, true)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_paid, false));
    end if;
    -- A netted expense credit (v_spent) books nothing here (0524): the
    -- member's receipt booked the expense against the member's account
    -- when it was approved, and the netting only settles that account.
  end loop;

  -- ── receipts and write-offs dated in the period ───────────────────────
  -- A settlement's payment is allocated to its sources, oldest first and to
  -- the cent (accounting_view.dart); the settlement itself books nothing.
  for m in
    with own as (
      -- A refunded credit note's match holds the amount paid OUT, positive
      -- (0436): it is money leaving the bank, signed as such.
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals,
             (case when x.resolution = 'refunded' and inv.total_cents < 0 and x.paid_cents > 0
                   then -x.paid_cents else x.paid_cents end)::bigint as paid,
             (case when x.resolution = 'refunded' and inv.total_cents < 0
                   then least(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                         where r.invoice_id = inv.id and r.status = 'confirmed'), 0) - abs(x.paid_cents), 0)
                   when inv.total_cents < 0 then x.paid_cents - public.invoice_paid_from_kept_credit_cents(inv.id)
                   else 0 end)::bigint as bank, -- its receipts are rows of their own, below
             x.writeoff_cents,
             x.matched_at, x.writeoff_at,
             public.provider_receipt_split(inv.id, x.payment_ledger_id, x.paid_cents) as clearing
        from public.invoices inv
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed'
       where inv.workspace_id = p_workspace_id
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), refunds as (
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, -r.amount_cents::bigint as paid,
             -r.amount_cents::bigint as bank, null::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, '[]'::jsonb as clearing,
             -- numbered as they were recorded, so a later part with an earlier day leaves the others their numbers
             row_number() over (partition by r.invoice_id order by r.created_datetime, r.id) as part,
             -- the movement of the bank that paid this part, not the one that paid another
             public.bank_refund_facts(p_workspace_id, r.invoice_id, r.id) as facts
        from public.credit_note_refunds r
        join public.invoices inv on inv.id = r.invoice_id
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed' and x.resolution = 'refunded'
       where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.way is distinct from 'credit'
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id, src.number, src.currency, src.total_cents, src.vat_totals,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as paid,
             0::bigint as bank, null::bigint as writeoff_cents,
             x.matched_at, x.writeoff_at, '[]'::jsonb as clearing
        from public.invoices st
        join public.invoice_matches x on x.invoice_id = st.id and x.status = 'confirmed'
        cross join lateral (
          select (e ->> 'invoice_id')::uuid as invoice_id, (e ->> 'total_cents')::bigint as total, n
            from jsonb_array_elements(coalesce(st.settles, '[]'::jsonb)) with ordinality y(e, n)) s
        join public.invoices src on src.id = s.invoice_id
       where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null
    )
    , receipts as (
      -- one receipt per payment that moved money, on its day; a grouping's are spread over its invoices
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals, r.cents as paid, r.cents as bank, 0::bigint as writeoff_cents,
             r.paid_at as matched_at, null::timestamptz as writeoff_at, r.clearing, r.part, r.facts
        from public.invoice_receipts(p_workspace_id, p_from, p_to) r
        join public.invoices inv on inv.id = r.invoice_id
       where r.cents <> 0
         and (r.grouped or (inv.total_cents >= 0 and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))))
    )
    select own.*, 1::bigint as part, null::jsonb as facts from own union all select refunds.* from refunds union all select * from receipts
    union all select alloc.*, 1::bigint, null::jsonb from alloc where paid > 0
  loop
    v_day := public.posting_day(m.matched_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and m.bank <> 0 then
      v_postings := v_postings || (select case when m.facts is null then public.posting_bank_entry(p_workspace_id, m.id, y.entry)
                                               else jsonb_build_array((y.entry -> 0) || m.facts) end from (select public.posting_entry('bank',
        case when m.bank < 0 then 'refund' else 'receipt' end, v_day, m.id, m.number, m.currency,
        public.provider_clearing_lines(p_issuer_site_id, v_day, m.bank, m.clearing)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.bank, false)) as entry) y);
      -- a further part says which one it is; every other entry stays as it was
      if m.part > 1 then
        v_postings := jsonb_set(v_postings, '{-1,part}', to_jsonb(m.part));
      end if;
    end if;
    v_rest := coalesce(m.writeoff_cents, m.total_cents - m.paid);
    v_day := public.posting_day(m.writeoff_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and v_rest > 0 then
      v_lines := '[]'::jsonb;
      v_n := greatest(jsonb_array_length(coalesce(m.vat_totals, '[]'::jsonb)), 1);
      v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                             from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) e), 0);
      v_left := v_rest;
      v_k := 0;
      for t in
        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'vat_cents')::bigint as vat,
               nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                                coalesce(e ->> 'category', 'S'), v_day), '') as grp
          from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
         order by n
      loop
        v_k := v_k + 1;
        v_part := case when v_k = v_n or v_gross = 0 then v_left else (v_rest * t.gross) / v_gross end;
        v_left := v_left - v_part;
        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- A deferred invoice's unpaid tax never left vat_pending (0526).
        v_lines := v_lines
          || public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_part - v_tax, true)
          || case when m.id = any(v_deferred)
                  then public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_tax, true)
                  else public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax, true) end;
      end loop;
      if v_k = 0 then
        v_lines := public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_rest, true);
      end if;
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_rest, false);
      v_postings := v_postings || public.posting_entry('other', 'write_off', v_day, m.id, m.number, m.currency, v_lines);
    end if;
  end loop;

  -- ── a provider's fee and payout through its clearing account (0698) ──
  if v_default then
    v_postings := v_postings
      || public.provider_settlement_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space);
  end if;

  -- ── the output tax released on its tax points (0521) ──────────────────
  for rel in
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, inv.number, inv.currency,
           nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                            coalesce(e ->> 'category', 'S'), (e ->> 'on')::date), '') as grp,
           sum((e ->> 'vat')::bigint)::bigint as vat
      from jsonb_array_elements(v_points) e
      join public.invoices inv on inv.id = (e ->> 'id')::uuid
     where (e ->> 'id')::uuid = any(v_deferred)
       and (e ->> 'on')::date between p_from and p_to
     group by 1, 2, 3, 4, 5
    having sum((e ->> 'vat')::bigint) <> 0
     order by 2, 3, 5
  loop
    v_postings := v_postings || public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, rel.currency,
      public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, true)
      || public.posting_line(p_issuer_site_id, 'vat_output', rel.grp, rel.d, rel.vat, false));
  end loop;

  -- ── purchases and the money paid on them (0519, 0524) ─────────────────
  -- A purchase document names no issuer: the workspace's default issuer
  -- books it. A supplier's bill is owed to `suppliers`; a member's receipt
  -- is credited to the member's account (`customers`), which an invoice
  -- later nets or a reimbursement pays.
  if v_default then
    for d in
      select pd.* from public.purchase_documents pd
       where pd.workspace_id = p_workspace_id and pd.state = 'approved'
         and (pd.kind = 'member_receipt'
              or (pd.kind in ('bill', 'credit_note')
                  and exists (select 1 from public.purchase_obligations o
                               where o.purchase_id = pd.id and o.creditor_kind = 'supplier')))
         and coalesce(pd.original_date, pd.received_on) between p_from and p_to
       order by coalesce(pd.original_date, pd.received_on), pd.original_reference
    loop
      v_day := coalesce(d.original_date, d.received_on);
      v_sign := case when d.kind = 'credit_note' then -1 else 1 end;
      v_lines := '[]'::jsonb;
      v_gross := 0;
      -- A taxed line whose deductible share is not qualified yet is never
      -- guessed: the bill waits, named.
      v_unqualified := exists (select 1 from public.purchase_lines q
                                where q.purchase_id = d.id and coalesce(q.tax_cents, 0) <> 0
                                  and q.recoverable_tax_cents is null);
      if v_unqualified then
        v_blockers := v_blockers || jsonb_build_object('unclassifiedTax:' || d.original_reference,
          jsonb_build_object('block', 'unclassifiedTax', 'subject', d.original_reference));
        continue;
      end if;
      for pl in select * from public.purchase_lines where purchase_id = d.id order by line_no loop
        v_tax := coalesce(pl.tax_cents, 0);
        v_rec := coalesce(pl.recoverable_tax_cents, 0);
        v_net := coalesce(pl.net_cents, pl.gross_cents - v_tax);
        v_gross := v_gross + pl.gross_cents;
        v_grp := case when pl.tax_rate_percent is null then null
                      else nullif(public.posting_rate_group(v_country, pl.tax_rate_percent, 'S', v_day), '') end;
        -- What the line is for decides its debit (0587): equipment, stock,
        -- a prepayment or a deposit is not an operating cost; an unmapped
        -- role blocks, named, instead of falling back to `expenses`. Goods
        -- for resale are a purchase of goods where the book maps that kind.
        v_lines := v_lines || public.posting_line(p_issuer_site_id,
          case pl.recognition_kind
            when 'asset' then 'fixed_assets'
            when 'stock' then public.posting_goods_role(p_issuer_site_id, 'purchases_goods', 'stock', null, v_day)
            when 'prepayment' then 'prepayments'
            when 'deposit' then 'deposits'
            else 'expenses' end, null, v_day,
                                                  v_sign * (v_net + v_tax - v_rec), true);
        if v_rec <> 0 then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, v_day, v_sign * v_rec, true);
        end if;
      end loop;
      v_lines := v_lines || public.posting_line(p_issuer_site_id,
        case when d.kind = 'member_receipt' then 'customers' else 'suppliers' end,
        null, v_day, v_sign * v_gross, false);
      v_postings := v_postings || public.posting_entry('purchases',
        case when d.kind = 'member_receipt' then 'member_receipt'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,
        v_day, d.id, d.original_reference, d.currency, v_lines);
    end loop;

    for pay in
      select a.amount_cents::bigint as amount, pd.id, pd.original_reference, pd.currency,
             coalesce(p.reported_paid_on, public.posting_day(a.created_datetime, v_tz, v_utc_days)) as paid_on,
             o.creditor_kind, a.payment_id
        from public.purchase_settlement_allocations a
        join public.purchase_obligations o on o.id = a.obligation_id
        join public.purchase_documents pd on pd.id = o.purchase_id
        left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.kind = 'payment'
         and pd.state = 'approved' and pd.kind in ('bill', 'credit_note', 'member_receipt')
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by 5, a.created_datetime, a.id
    loop
      if pay.paid_on between p_from and p_to then
        v_postings := v_postings || jsonb_build_array((public.posting_entry('bank',
          case when pay.creditor_kind = 'member' then 'reimbursement' else 'supplier_payment' end,
          pay.paid_on, pay.id, pay.original_reference, pay.currency,
          public.posting_line(p_issuer_site_id,
            case when pay.creditor_kind = 'member' then 'customers' else 'suppliers' end,
            null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));
      end if;
    end loop;
  end if;

  -- ── the acquisition tax of a service bought abroad (0622) ────────────
  -- Dr vat_input (deductible) and Dr expenses (the rest) / Cr vat_output
  -- (the tax owed), on the expense's tax point (#3152).
  if v_default then
    for t in
      select a.expense_id, a.tax_point, a.percent,
             (sum(a.gross_cents - a.net_cents) filter (where a.category = 'acquisition'))::bigint as owed,
             coalesce(sum(a.gross_cents - a.net_cents) filter (where a.category in ('S', 'asset')), 0)::bigint as deductible
        from public.vat_input_amounts(p_workspace_id, p_from, p_to) a
       group by a.expense_id, a.tax_point, a.percent
      having count(*) filter (where a.category = 'acquisition') > 0
       order by a.tax_point, a.expense_id
    loop
      v_grp := public.posting_rate_group(v_country, t.percent, 'S', t.tax_point);
      v_postings := v_postings || public.posting_entry('purchases', 'acquisition_tax', t.tax_point,
        t.expense_id, left(t.expense_id::text, 8),
        (select ws.currency_code from public.workspaces ws where ws.id = p_workspace_id),
        public.posting_line(p_issuer_site_id, 'vat_input', v_grp, t.tax_point, t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'expenses', null, t.tax_point, t.owed - t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, t.tax_point, t.owed, false));
    end loop;
  end if;

  -- ── what no issuer answers for: taken out, counted and named ──────────
  if not isempty(v_unissued) then
    select coalesce(jsonb_agg(e.p order by e.n) filter (where not e.left_out), '[]'::jsonb),
           count(distinct e.p ->> 'document_id') filter (where e.left_out),
           (array_agg(coalesce(nullif(e.p ->> 'document_number', ''), e.p ->> 'document_id')
                      order by e.p ->> 'date', e.n) filter (where e.left_out))[1]
      into v_postings, v_n, v_grp
      from (select x.p, x.n,
                   (x.p ->> 'date')::date <@ v_unissued
                   and not exists (select 1 from public.invoices inv
                                    where inv.id = (x.p ->> 'document_id')::uuid
                                      and inv.site_id = p_issuer_site_id) as left_out
              from jsonb_array_elements(v_postings) with ordinality x(p, n)) e;
    if v_n > 0 then
      v_blockers := v_blockers || jsonb_build_object('documents_without_issuer',
        jsonb_build_object('block', 'documents_without_issuer', 'subject', v_grp, 'count', v_n));
    end if;
  end if;

  -- ── a purchase in another currency, at its recorded rate ──────────────
  -- A purchase document in another currency than the space's is booked,
  -- with its payments, in the space's currency at the rate recorded with it
  -- (`posting_at_rate`); each line keeps its original amount and the entry
  -- names its original currency and rate. Without a recorded rate the
  -- entry blocks, named `reference (currency)`. An invoice is issued in the
  -- space's currency and passes as it is.
  v_converted := '[]'::jsonb;
  for v_entry in select p from jsonb_array_elements(v_postings) p loop
    if v_entry.p ->> 'currency' = v_space
       or v_entry.p ->> 'kind' not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',
                                 'supplier_payment', 'reimbursement') then
      v_converted := v_converted || jsonb_build_array(v_entry.p);
      continue;
    end if;
    select * into v_fx from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = (v_entry.p ->> 'document_id')::uuid
       and x.currency = v_entry.p ->> 'currency' and x.functional_currency = v_space;
    if v_fx.id is null then
      v_grp := coalesce(nullif(v_entry.p ->> 'document_number', ''), v_entry.p ->> 'document_id')
               || ' (' || (v_entry.p ->> 'currency') || ')';
      v_blockers := v_blockers || jsonb_build_object('missingRate:' || v_grp,
        jsonb_build_object('block', 'missingRate', 'subject', v_grp));
      continue;
    end if;
    v_converted := v_converted || jsonb_build_array(
      public.posting_at_rate(v_entry.p, v_space, v_fx.rate, v_fx.rate_date, v_fx.source));
  end loop;
  v_postings := v_converted;

  -- ── what blocks, each named once ──────────────────────────────────────
  select v_blockers || coalesce(jsonb_object_agg(b ->> 'block' || ':' || (b ->> 'subject'), b), '{}'::jsonb)
    into v_blockers
    from jsonb_array_elements(v_postings) p, jsonb_array_elements(p -> 'lines') l,
         lateral (select l -> 'blocked' as b) q
   where l ? 'blocked';

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to),
    'postings', coalesce((
      select jsonb_agg(jsonb_set(p, '{lines}', coalesce((
               select jsonb_agg(l order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
                where not l ? 'blocked'), '[]'::jsonb))
             order by (p ->> 'date'), array_position(array['sales', 'bank', 'purchases', 'other'], p ->> 'journal'),
                      (p ->> 'document_number'), coalesce((p ->> 'part')::bigint, 1))
        from jsonb_array_elements(v_postings) p), '[]'::jsonb),
    'blockers', coalesce((select jsonb_agg(v order by k) from jsonb_each(v_blockers) e(k, v)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;
grant execute on function public.compute_postings(uuid, uuid, date, date) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1330);
