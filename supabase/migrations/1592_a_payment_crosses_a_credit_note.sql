-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions; a movement tells one more list, which an app of the last release does not read)
--
-- The bank pays a bill in full although a credit note had lowered it: the transfer was on its way when the note came.
--   * Such a movement is offered the bill with what the note took off (crossed_bills): when it names the supplier, or when its amount
--     is the bill's as it was before the note.
--   * pay_credited_bill_from_bank_line_v1 gives back as much of the notes as the movement pays above what remained, newest note first,
--     and pays the bill. What is given back the supplier owes, as with a note that comes after the payment: it is used for a later bill or
--     matched when the supplier pays it back.
--   * The note stays applied, so nothing of cost and tax in the books moves.
--   * A note of which the supplier owes a part already, and the withdrawal of a bill an invoice replaced, are not given back.

-- the text p_def with p_old replaced by p_new; it stops unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language plpgsql as $fn$
begin
  if p_def is null or length(p_def) - length(replace(p_def, p_old, '')) <> length(p_old) then
    raise exception 'the text to replace does not stand exactly once: %', left(p_old, 120) using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

-- What notes settle of a payable and can become a debt of the supplier again, the newest first.
create function public.purchase_notes_to_give_back(p_obligation_id uuid)
returns table (allocation_id uuid, credit_document_id uuid, supplier_credit_id uuid, amount_cents bigint, place bigint)
language sql stable security definer set search_path = public as $fn$
  select a.id, a.credit_document_id, a.supplier_credit_id, a.amount_cents, row_number() over (order by a.created_datetime desc, a.id) -- real time: which note was applied last is evidence
    from public.purchase_settlement_allocations a
    join public.purchase_documents n on n.id = a.credit_document_id and n.workspace_id = a.workspace_id
   where a.obligation_id = p_obligation_id and a.kind = 'credit' and n.state = 'approved' and n.gives_way_to is null
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
     and (a.supplier_credit_id is not null
          or not exists (select 1 from public.purchase_supplier_credits c where c.credit_document_id = a.credit_document_id));
$fn$;
revoke execute on function public.purchase_notes_to_give_back(uuid) from public, anon, authenticated;

-- Pays a bill from a movement out with more than remained after its credit notes: the supplier owes the difference.
create function public.pay_credited_bill_from_bank_line_v1(p_line_id uuid, p_obligation_id uuid, p_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  o public.purchase_obligations;
  n record;
  v_over bigint;
  v_back bigint;
  v_revision int := p_revision;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then
    perform public.refuse('DKN01', null, 'you may not do this for the bank statements');
  end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  -- the same request again, a movement that is not open and a bill that is no open one are answered below, by the payment itself
  if p_request_id is not null and v_line.state = 'open' and v_line.amount_cents < 0 and v_line.invoice_id is null
     and not exists (select 1 from public.outgoing_payments p where p.workspace_id = v_ws and p.request_id = p_request_id) then
    select * into o from public.purchase_obligations
     where id = p_obligation_id and workspace_id = v_ws and creditor_kind = 'supplier' and state = 'open' and currency = v_line.currency for update;
    if o.id is not null then
      if o.revision <> coalesce(p_revision, 0) then
        raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
      end if;
      select public.bank_line_left_cents(v_line) - o.amount_cents + coalesce(sum(a.amount_cents), 0) into v_over
        from public.purchase_settlement_allocations a where a.workspace_id = v_ws and a.obligation_id = o.id;
      for n in select * from public.purchase_notes_to_give_back(o.id) x order by x.place loop
        exit when v_over <= 0;
        v_back := least(v_over, n.amount_cents);
        v_over := v_over - v_back;
        insert into public.purchase_settlement_allocations
          (workspace_id, obligation_id, kind, amount_cents, original_allocation_id, credit_document_id, supplier_credit_id, request_id, actor_member_id)
        values (v_ws, o.id, 'reversal', -n.amount_cents, n.allocation_id, n.credit_document_id, n.supplier_credit_id, p_request_id, v_me);
        if n.amount_cents > v_back then
          insert into public.purchase_settlement_allocations
            (workspace_id, obligation_id, kind, amount_cents, credit_document_id, supplier_credit_id, request_id, actor_member_id)
          values (v_ws, o.id, 'credit', n.amount_cents - v_back, n.credit_document_id, n.supplier_credit_id, p_request_id, v_me);
        end if;
        if n.supplier_credit_id is null then
          insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
          values (v_ws, o.creditor_supplier_id, n.credit_document_id, o.currency, v_back);
        end if;
        v_revision := o.revision + 1;
      end loop;
      update public.purchase_obligations set revision = v_revision where id = o.id and revision <> v_revision;
    end if;
  end if;
  return public.pay_bill_from_bank_line_v1(p_line_id, p_obligation_id, v_revision, p_request_id);
end;
$fn$;
revoke execute on function public.pay_credited_bill_from_bank_line_v1(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.pay_credited_bill_from_bank_line_v1(uuid, uuid, int, uuid) to authenticated;

do $do$
declare
  v_def text := pg_get_functiondef('public.bank_line_supplier_money(bank_statement_lines, boolean, boolean, boolean)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$
  )
  select jsonb_build_object($a$, $a$
  ), crossed as (
    -- bills a credit note lowered and the movement pays in full all the same
    select o.id, o.revision, o.due_on, o.amount_cents, o.creditor_supplier_id as supplier_id, coalesce(d.original_reference, '') as reference,
           r.remaining_cents, g.credited_cents, r.remaining_cents + g.credited_cents = line.left_cents as exact
      from line, public.purchase_obligations o
      left join public.purchase_documents d on d.id = o.purchase_id
     cross join lateral (select coalesce(sum(x.amount_cents), 0)::bigint as credited_cents from public.purchase_notes_to_give_back(o.id) x) g
     cross join lateral (select o.amount_cents - coalesce(sum(a.amount_cents), 0)::bigint as remaining_cents
                           from public.purchase_settlement_allocations a where a.obligation_id = o.id) r
     where p_matches and not line.money_in and line.open and line.left_cents > 0
       and o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier' and o.state = 'open' and o.currency = l.currency
       and exists (select 1 from public.purchase_settlement_allocations a where a.obligation_id = o.id and a.kind = 'credit')
       and g.credited_cents > 0 and line.left_cents > r.remaining_cents
  )
  select jsonb_build_object($a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    'waiting_bills', coalesce(($a$, $a$    'crossed_bills', coalesce((
        select jsonb_agg(jsonb_build_object('id', x.id, 'revision', x.revision, 'supplier', su.name, 'reference', x.reference, 'due_on', x.due_on,
                         'amount_cents', x.amount_cents, 'remaining_cents', x.remaining_cents, 'credited_cents', x.credited_cents)
                         order by x.exact desc, x.due_on nulls last, x.id)
          from crossed x join public.suppliers su on su.id = x.supplier_id
         where x.exact or public.bank_line_names_supplier(l, x.supplier_id)), '[]'::jsonb),
    'waiting_bills', coalesce(($a$);
  execute v_def;
  -- a note of which a part was given back settles its bill by the row that was written for the rest
  execute pg_temp.anchor_replace(pg_get_functiondef('public.take_back_supplier_credit_note_v1(uuid, uuid, integer, text, uuid)'::regprocedure),
    $a$x.credit_document_id = d.id and x.kind = 'credit' and x.supplier_credit_id is null;$a$,
    $a$x.credit_document_id = d.id and x.kind = 'credit' and x.supplier_credit_id is null
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = x.id);$a$);
end
$do$;

select public.set_deskilo_schema_version(1592);
