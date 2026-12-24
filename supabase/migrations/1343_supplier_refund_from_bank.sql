-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a table, two new commands and further fields in three reads; an app of the last release reads a line that carries a
--  supplier's refund as matched and offers nothing more for it)
--
-- Money a supplier pays back is matched to what the supplier owes.
--   * match_bank_line_supplier_credit_v1 takes from a movement in the smaller of what is left of it and of the credit; one
--     movement carries several credits of one supplier. unmatch_bank_line_supplier_credit_v1 gives them back.
--   * What is left of a credit counts its uses for bills and its refunds together (purchase_supplier_credit_left).
--   * The books carry the money on the value day of the movement: bank against the supplier's account. Cost and tax were
--     booked with the credit note and do not move.
--   * Every other command that decides a movement in refuses one that carries such a refund.

-- ── the money that came back ────────────────────────────────────────────────
-- One row is money received for a credit; a taking-back is a row of its own, of the same amount with the sign turned.
create table public.purchase_supplier_refunds (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  supplier_credit_id uuid not null,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  amount_cents bigint not null check (amount_cents <> 0),
  received_on date not null,
  original_refund_id uuid,
  reason text not null default '' check (char_length(reason) <= 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  unique (workspace_id, id),
  constraint purchase_supplier_refunds_once unique (original_refund_id),
  foreign key (workspace_id, supplier_credit_id) references public.purchase_supplier_credits (workspace_id, id) on delete cascade,
  foreign key (workspace_id, original_refund_id) references public.purchase_supplier_refunds (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((original_refund_id is null) = (amount_cents > 0)),
  check ((original_refund_id is null) = (reason = ''))
);
select public.ensure_system_columns('purchase_supplier_refunds');
select public.ensure_table_guards('public.purchase_supplier_refunds', array['viewFinances', 'managePurchases', 'recordOutgoingPayments'], null);
create index purchase_supplier_refunds_credit on public.purchase_supplier_refunds (supplier_credit_id);
create index purchase_supplier_refunds_line on public.purchase_supplier_refunds (line_id);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('purchase_supplier_refunds', null);
-- END EXPORT TABLE ROWS

-- What is left of what a supplier owes: its amount less every use for a bill and every refund that was not taken back.
-- restates 1341
create or replace function public.purchase_supplier_credit_left(p_credit_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select c.amount_cents
       - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.supplier_credit_id = c.id), 0)::bigint
       - coalesce((select sum(r.amount_cents) from public.purchase_supplier_refunds r where r.supplier_credit_id = c.id), 0)::bigint
    from public.purchase_supplier_credits c where c.id = p_credit_id;
$fn$;
revoke execute on function public.purchase_supplier_credit_left(uuid) from public, anon, authenticated;

-- Refunds are added, never edited, and never above what is left of the credit, also when a bill uses the same credit in
-- another session at that moment: both take the row of the credit first.
create function public.purchase_supplier_refund_check() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  r public.purchase_supplier_refunds;
begin
  if tg_op = 'UPDATE' then
    raise exception 'a supplier''s refund is never edited, it is taken back' using errcode = 'DKD01';
  end if;
  perform 1 from public.purchase_supplier_credits where id = new.supplier_credit_id for update;
  if new.original_refund_id is not null then
    select * into r from public.purchase_supplier_refunds where id = new.original_refund_id;
    if (r.supplier_credit_id, r.line_id, r.amount_cents, r.received_on)
       is distinct from (new.supplier_credit_id, new.line_id, -new.amount_cents, new.received_on) then
      raise exception 'a taking-back repeats the refund it names' using errcode = 'DKD01';
    end if;
  elsif new.amount_cents > public.purchase_supplier_credit_left(new.supplier_credit_id) then
    raise exception 'a supplier pays back never more than is left of the credit' using errcode = 'DKD01';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_supplier_refund_check() from public, anon, authenticated;
create trigger purchase_supplier_refund_check before insert or update on public.purchase_supplier_refunds
  for each row execute function public.purchase_supplier_refund_check();

-- How much of a movement in is a supplier's refund; 0 for every other movement.
create function public.bank_line_refunded_cents(p_line_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(r.amount_cents), 0)::bigint from public.purchase_supplier_refunds r where r.line_id = p_line_id;
$fn$;
revoke execute on function public.bank_line_refunded_cents(uuid) from public, anon, authenticated;

-- ── the two commands ────────────────────────────────────────────────────────
-- What both commands answer: the movement as it stands now and the credits the act touched.
create function public.bank_line_refund_answer(p_line_id uuid, p_credit_ids uuid[]) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l),
           'remaining_cents', l.amount_cents - public.bank_line_refunded_cents(l.id), 'replayed', false,
           'credits', coalesce((select jsonb_agg(public.purchase_credit_note_json(c.credit_document_id) order by c.created_datetime, c.id)
                                  from public.purchase_supplier_credits c where c.id = any(p_credit_ids)), '[]'::jsonb))
    from public.bank_statement_lines l where l.id = p_line_id;
$fn$;
revoke execute on function public.bank_line_refund_answer(uuid, uuid[]) from public, anon, authenticated;

-- Matches money in to what a supplier owes: the smaller of what is left of the movement and of the credit.
create function public.match_bank_line_supplier_credit_v1(p_line_id uuid, p_credit_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  c public.purchase_supplier_credits;
  v_digest text;
  v_done jsonb;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then
    perform public.refuse('DKN01', null, 'you may not do this for the bank statements');
  end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  perform public.command_actor(v_ws, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  -- The order of the locks is that of a bill paid from a line: the line, the request, the space, the credit.
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || coalesce(p_credit_id::text, ''));
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_refund', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no refund of a supplier');
  end if;
  if v_line.state <> 'open' or public.bank_line_status(v_line) <> 'open' then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'this movement is not open');
  end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select * into c from public.purchase_supplier_credits where id = p_credit_id and workspace_id = v_ws for update;
  if c.id is null then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "unknown"}'::jsonb, 'unknown supplier credit');
  end if;
  if c.currency <> v_line.currency then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_credits"}'::jsonb, 'the credit is in another currency than the movement');
  end if;
  if exists (select 1 from public.purchase_supplier_refunds r
               join public.purchase_supplier_credits o on o.id = r.supplier_credit_id
              where r.line_id = v_line.id and o.supplier_id <> c.supplier_id
              group by r.supplier_credit_id having sum(r.amount_cents) > 0) then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "another_supplier"}'::jsonb, 'this movement carries the refund of another supplier');
  end if;
  v_left := public.purchase_supplier_credit_left(c.id);
  if v_left <= 0 then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "nothing_left"}'::jsonb, 'nothing is left of this credit');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'refund'),
      'this refund is dated inside a closed period of the books');
  end if;

  insert into public.purchase_supplier_refunds
    (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, request_id, actor_member_id)
  values (v_ws, c.id, v_line.id, least(v_left, v_line.amount_cents - public.bank_line_refunded_cents(v_line.id)),
          v_line.value_date, p_request_id, v_me);
  return public.purchase_request_end(v_ws, p_request_id, 'match_refund', v_digest,
    public.bank_line_refund_answer(v_line.id, array[c.id]));
end;
$fn$;
revoke execute on function public.match_bank_line_supplier_credit_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.match_bank_line_supplier_credit_v1(uuid, uuid, uuid) to authenticated;

-- Takes back every refund a movement carries, with the reason: the credits are owed again and the movement is open.
create function public.unmatch_bank_line_supplier_credit_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  v_refunds uuid[];
  v_credits uuid[];
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then
    perform public.refuse('DKN01', null, 'you may not do this for the bank statements');
  end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  perform public.command_actor(v_ws, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || v_reason);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'unmatch_refund', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_reason = '' then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "required"}'::jsonb, 'state why the match is undone');
  end if;
  if char_length(v_reason) > 300 then
    perform public.refuse('DKB02', '{"field": "reason", "reason": "too_long"}'::jsonb, 'the reason is longer than 300 characters');
  end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select array_agg(r.id order by r.supplier_credit_id, r.id), array_agg(distinct r.supplier_credit_id)
    into v_refunds, v_credits
    from public.purchase_supplier_refunds r
   where r.line_id = v_line.id and r.original_refund_id is null
     and not exists (select 1 from public.purchase_supplier_refunds b where b.original_refund_id = r.id);
  if v_refunds is null then
    perform public.refuse('DKB01', '{"field": "line", "reason": "no_refund"}'::jsonb, 'this movement carries no refund of a supplier');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB06', jsonb_build_object('day', v_line.value_date, 'what', 'refund'),
      'this refund is dated inside a closed period of the books');
  end if;

  insert into public.purchase_supplier_refunds
    (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, original_refund_id, reason, request_id, actor_member_id)
  select r.workspace_id, r.supplier_credit_id, r.line_id, -r.amount_cents, r.received_on, r.id, v_reason, p_request_id, v_me
    from public.purchase_supplier_refunds r where r.id = any(v_refunds) order by r.supplier_credit_id, r.id;
  return public.purchase_request_end(v_ws, p_request_id, 'unmatch_refund', v_digest,
    public.bank_line_refund_answer(v_line.id, v_credits));
end;
$fn$;
revoke execute on function public.unmatch_bank_line_supplier_credit_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unmatch_bank_line_supplier_credit_v1(uuid, text, uuid) to authenticated;

-- ── the functions that read it ──────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = 1
              then replace(p_def, p_old, p_new) end;
$$;

do $patch$
declare
  r record;
  v_new text;
begin
  for r in select * from (values
    -- a movement in is matched once nothing of it is left; until then it stays open with the rest
    ('bank_line_status',
     $a$    when l.payment_ledger_id is not null then coalesce($a$,
     $b$    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    when l.payment_ledger_id is not null then coalesce($b$),
    -- set aside, a payout's arrival, a transfer between own accounts and a returned payment ask this
    ('bank_line_is_unmapped',
     $a$  select l.outgoing_payment_id is null$a$,
     $b$  select l.outgoing_payment_id is null and public.bank_line_refunded_cents(l.id) = 0$b$),
    -- the four commands that make a movement in a customer's payment
    ('match_bank_line_v1', '', ''),
    ('allocate_bank_line_v1', '', ''),
    ('take_bank_line_payment_v1', '', ''),
    ('attach_bank_line_payment_v1', '', ''),
    -- money in that is partly a supplier's refund is unmatched for its rest only
    ('kpi_bank_movements',
     'case when l.amount_cents < 0 then public.bank_line_left_cents(l) else l.amount_cents::bigint end as left_cents',
     'case when l.amount_cents < 0 then public.bank_line_left_cents(l) else l.amount_cents::bigint - public.bank_line_refunded_cents(l.id) end as left_cents'),
    ('purchase_credit_note_json',
     $a$           'uses', coalesce($a$,
     $b$           'refunds', coalesce((select jsonb_agg(jsonb_build_object(
                'refund_id', r.id, 'line_id', r.line_id, 'amount_cents', r.amount_cents, 'received_on', r.received_on)
                order by r.received_on, r.id)
              from public.purchase_supplier_refunds r
             where r.supplier_credit_id = c.id and r.original_refund_id is null
               and not exists (select 1 from public.purchase_supplier_refunds b where b.original_refund_id = r.id)), '[]'::jsonb),
           'uses', coalesce($b$),
    -- the bill a credit note names, also while the note is a draft
    ('purchase_detail_v1',
     $a$    'original_reference', d.original_reference, 'original_date', d.original_date,$a$,
     $b$    'original_reference', d.original_reference, 'original_date', d.original_date,
    'original_document_id', d.original_document_id,$b$)
  ) as p(fn, old, new) loop
    v_new := pg_get_functiondef(('public.' || r.fn)::regproc);
    v_new := pg_temp.anchor_replace(v_new,
      case r.old when '' then '  if v_line.amount_cents <= 0 then' else r.old end,
      case r.old when '' then $b$  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then$b$ else r.new end);
    if v_new is null then
      raise exception '% is not the function this patch was written for', r.fn using errcode = 'P0001';
    end if;
    execute v_new;
  end loop;

  -- the refund and its taking-back, on the value day of the movement: bank against the supplier's account
  v_new := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_new, '    -- ── the tax of bought services released as the bill is settled ──────',
    $b$    -- ── money a supplier paid back for a credit note, and its taking-back ──
    -- Cost and tax were booked with the note: the money only settles what the supplier owed for it.
    for pay in
      select r.amount_cents as amount, pd.id, pd.original_reference, pd.currency, r.received_on as paid_on, bl.reference
        from public.purchase_supplier_refunds r
        join public.purchase_supplier_credits c on c.id = r.supplier_credit_id
        join public.purchase_documents pd on pd.id = c.credit_document_id
        join public.bank_statement_lines bl on bl.id = r.line_id
       where r.workspace_id = p_workspace_id and pd.state = 'approved' and r.received_on between p_from and p_to
       order by r.received_on, r.created_datetime, r.original_refund_id is not null, r.id
    loop
      v_postings := array_append(v_postings, (public.posting_entry('bank', 'supplier_refund',
        pay.paid_on, pay.id, pay.original_reference, pay.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)
        || public.posting_line(p_issuer_site_id, 'suppliers', null, pay.paid_on, pay.amount, false)) -> 0)
        || jsonb_build_object('value_date', pay.paid_on)
        || case when pay.reference <> '' then jsonb_build_object('bank_reference', pay.reference) else '{}'::jsonb end);
    end loop;

    -- ── the tax of bought services released as the bill is settled ──────$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$'supplier_payment', 'reimbursement') then$a$,
    $b$'supplier_payment', 'supplier_refund', 'reimbursement') then$b$);
  if v_new is null then
    raise exception 'compute_postings is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1343);
