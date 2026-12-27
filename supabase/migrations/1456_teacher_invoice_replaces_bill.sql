-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release links an invoice as before and reads the statement with the invoice as its bill; it shows a withdrawn
-- bill as settled, and leaves the new choice per supplier alone)
--
-- The invoice of a teacher takes the place of the bill the app wrote.
--
--   * purchase_documents.gives_way_to: set on a document the app writes to withdraw a bill of its own, and names the invoice the
--     bill gives way to. It is of the kind of a credit note, so everything that adds up purchases already counts it with the sign
--     turned; what lists credit notes leaves it out, and the books and the source of an export name it as what it is.
--   * session_fee_statement_link_invoice_v1 withdraws an approved bill without a payment and without a credit; one that is paid
--     or credited in part stays, as before. The withdrawal undoes a decision, so whoever links then also needs the right to
--     approve expenses, and somebody else decides it where they captured or submitted the invoice.
--   * suppliers.fee_on_confirm: whether a confirmed statement of this supplier writes a bill or waits for the invoice. Empty,
--     the setting sessions.fee_on_confirm of the business holds.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- audience: all row readers
alter table public.purchase_documents add column gives_way_to uuid;
alter table public.purchase_documents
  add constraint purchase_documents_gives_way_fkey
  foreign key (workspace_id, gives_way_to) references public.purchase_documents (workspace_id, id),
  add constraint purchase_documents_gives_way_check
  check (gives_way_to is null or (kind = 'credit_note' and original_document_id is not null));
-- a bill is withdrawn once
create unique index purchase_documents_one_withdrawal on public.purchase_documents (original_document_id) where gives_way_to is not null;

-- audience: all row readers
alter table public.suppliers add column fee_on_confirm text check (fee_on_confirm in ('generate', 'await'));

-- Withdraws the approved bill [p_bill_id] the app wrote, in favour of [p_invoice_id]: a document with the bill's lines and the sign
-- turned, booked today so that no earlier period changes, which settles the whole payable. The caller holds the bill, the invoice
-- and the payable, and has made sure that nothing is paid or credited. Answers the id of the document.
create function public.purchase_bill_withdraw(p_bill_id uuid, p_invoice_id uuid, p_member_id uuid, p_request_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  b public.purchase_documents;
  o public.purchase_obligations;
  v_id uuid;
  v_today date;
begin
  select * into b from public.purchase_documents x where x.id = p_bill_id;
  select * into o from public.purchase_obligations x where x.purchase_id = b.id and x.creditor_kind = 'supplier';
  v_today := public.workspace_today(b.workspace_id);
  insert into public.purchase_documents
    (workspace_id, kind, supplier_id, original_reference, original_date, received_on, service_from, service_to, currency, category,
     category_id, submitter_member_id, submitted_by_member_id, payer_kind, original_document_id, gives_way_to)
  values (b.workspace_id, 'credit_note', b.supplier_id,
          -- the number of the invoice: it is what the books and the lists name the withdrawal by
          (select i.original_reference from public.purchase_documents i where i.id = p_invoice_id),
          v_today, v_today, b.service_from, b.service_to, b.currency, b.category, b.category_id, p_member_id, p_member_id, 'unpaid', b.id, p_invoice_id)
  returning id into v_id;
  -- every column of a line, those a later migration adds as well: the withdrawal mirrors its bill
  insert into public.purchase_lines
  select (jsonb_populate_record(null::public.purchase_lines,
                                to_jsonb(l) || jsonb_build_object('id', gen_random_uuid(), 'purchase_id', v_id))).*
    from public.purchase_lines l where l.purchase_id = b.id;
  insert into public.document_exchange_rates
    (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source, recorded_by_member_id)
  select x.workspace_id, x.document_kind, v_id, x.currency, x.functional_currency, x.rate, x.rate_date, x.source, x.recorded_by_member_id
    from public.document_exchange_rates x
   where x.workspace_id = b.workspace_id and x.document_kind = 'purchase' and x.document_id = b.id;
  update public.purchase_documents x
     set state = 'approved', decided_by_member_id = p_member_id, decided_at = now(),
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where x.id = v_id;
  insert into public.purchase_settlement_allocations (workspace_id, obligation_id, kind, amount_cents, credit_document_id, request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', o.amount_cents, v_id, p_request_id, p_member_id);
  update public.purchase_obligations x set revision = x.revision + 1 where x.id = o.id;
  return v_id;
end;
$fn$;
revoke execute on function public.purchase_bill_withdraw(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- What withdrew the bill [p_purchase_id], asked by the bill or by the document that withdraws it: that document, its day, the bill and
-- the invoice. Null for every other purchase.
create function public.purchase_withdrawal_json(p_purchase_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('id', w.id, 'date', w.original_date, 'bill_id', w.original_document_id,
                            'invoice_id', i.id, 'invoice_reference', i.original_reference)
    from public.purchase_documents w join public.purchase_documents i on i.id = w.gives_way_to
   where (w.original_document_id = p_purchase_id or w.id = p_purchase_id) and w.gives_way_to is not null;
$fn$;
revoke execute on function public.purchase_withdrawal_json(uuid) from public, anon, authenticated;

-- What a confirmed statement of supplier [p_supplier_id] does: 'generate' writes a bill, 'await' waits for the invoice. The choice of
-- the supplier, or the setting of the business where there is none.
create function public.session_fee_on_confirm(p_workspace_id uuid, p_supplier_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce((select s.fee_on_confirm from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_supplier_id),
                  public.setting_value(p_workspace_id, 'sessions.fee_on_confirm') #>> '{}', '');
$fn$;
revoke execute on function public.session_fee_on_confirm(uuid, uuid) from public, anon, authenticated;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    ('public.session_fee_statement_link_invoice_v1(uuid, uuid, uuid, uuid, bigint)', $a$  v_paid bigint := 0;$a$, $b$  v_paid bigint := 0;
  v_gives_way boolean;
  v_rule text;
  v_withdrawal uuid;$b$),
    ('public.session_fee_statement_link_invoice_v1(uuid, uuid, uuid, uuid, bigint)', $a$  if o.id is not null and (v_credited < o.amount_cents or v_paid <> 0) then$a$,
     $b$  -- a bill the app wrote that nobody paid or credited is withdrawn below, whatever the invoice states
  v_gives_way := coalesce(o.state in ('open', 'held') and v_credited = 0 and v_paid = 0, false);
  -- withdrawing it undoes a decision: it asks what applying a credit note asks, and before anything is written
  if v_gives_way then
    if not public.has_permission(p_workspace_id, 'approveExpenses') then
      perform public.refuse('DKO18', '{"reason": "withdrawal_right"}'::jsonb,
        'the approved bill is withdrawn by somebody who may approve expenses');
    end if;
    -- one's own as in the decision on a bill: captured or submitted
    if i.submitter_member_id = v_me or i.submitted_by_member_id = v_me then
      v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, o.amount_cents, v_me));
      if v_rule is null then
        perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
          'another person must withdraw the bill for an invoice you captured');
      end if;
    end if;
  end if;
  if o.id is not null and not v_gives_way and (v_credited < o.amount_cents or v_paid <> 0) then$b$),
    ('public.session_fee_statement_link_invoice_v1(uuid, uuid, uuid, uuid, bigint)', $a$    if t.document_origin = 'generated' and d.state in ('draft', 'pending') then$a$,
     $b$    if v_gives_way then
      v_withdrawal := public.purchase_bill_withdraw(d.id, i.id, v_me, p_request_id);
      if v_rule in ('sole', 'test_side') then
        perform public.record_sole_decision(p_workspace_id, v_me, 'bill_withdrawn', o.amount_cents, o.currency, v_withdrawal);
      end if;
    end if;
    if t.document_origin = 'generated' and d.state in ('draft', 'pending') then$b$),
    ('public.session_fee_statement_confirm_v1(uuid, uuid, integer, uuid, boolean, bigint, boolean)',
     $a$coalesce(public.setting_value(p_workspace_id, 'sessions.fee_on_confirm') #>> '{}', '') = 'generate'$a$,
     $b$public.session_fee_on_confirm(p_workspace_id, t.supplier_id) = 'generate'$b$),
    ('public.session_fee_statement_json(public.session_fee_statements)', $a$    'accepted_difference_minor', t.accepted_difference_minor);$a$,
     $b$    'accepted_difference_minor', t.accepted_difference_minor,
    'on_confirm', public.session_fee_on_confirm(t.workspace_id, t.supplier_id));$b$),
    ('public.session_fee_rule_save_v1(uuid, uuid, jsonb)', $a$  select e.kind into v_kind from public.session_practitioner_engagements e$a$,
     $b$  if p_rule ->> 'fee_on_confirm' not in ('generate', 'await') then
    perform public.refuse('DKO18', '{"reason": "on_confirm"}'::jsonb, 'a confirmed statement writes the bill or waits for the invoice');
  end if;
  select e.kind into v_kind from public.session_practitioner_engagements e$b$),
    ('public.session_fee_rule_save_v1(uuid, uuid, jsonb)', $a$  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest, public.session_fee_rule_json(o));$a$,
     $b$  -- the choice is the supplier's: it holds for everybody who teaches through them
  update public.suppliers s set fee_on_confirm = p_rule ->> 'fee_on_confirm'
   where p_rule ->> 'fee_on_confirm' is not null and s.fee_on_confirm is distinct from p_rule ->> 'fee_on_confirm'
     and s.workspace_id = p_workspace_id
     and s.id in (select l.supplier_id from public.session_practitioner_engagement_suppliers l where l.engagement_id = o.engagement_id);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'fee_rule', v_digest, public.session_fee_rule_json(o));$b$),
    ('public.compute_postings(uuid, uuid, date, date)', $a$when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,$a$,
     $b$when d.gives_way_to is not null then 'supplier_bill_withdrawn'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,$b$),
    ('public.compute_postings(uuid, uuid, date, date)', $a$not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',$a$,
     $b$not in ('supplier_bill', 'supplier_bill_withdrawn', 'supplier_credit_note', 'member_receipt',$b$),
    ('public.purchase_detail_v1(uuid, uuid)', $a$n.original_document_id = d.id and n.kind = 'credit_note'), '[]'::jsonb),$a$,
     $b$n.original_document_id = d.id and n.kind = 'credit_note' and n.gives_way_to is null), '[]'::jsonb),
    'withdrawal', case when v_wide then public.purchase_withdrawal_json(d.id) end,$b$),
    ('public.purchase_obligation_json(public.purchase_obligations)', $a$and n.kind = 'credit_note' and n.state = 'approved'), '[]'::jsonb) else '[]'::jsonb end,$a$,
     $b$and n.kind = 'credit_note' and n.state = 'approved' and n.gives_way_to is null), '[]'::jsonb) else '[]'::jsonb end,
    'withdrawal', case when p_ob.creditor_kind = 'supplier' then public.purchase_withdrawal_json(p_ob.purchase_id) end,$b$),
    ('public.qualify_purchase_tax_v1(uuid, uuid, uuid, jsonb, date)', $a$  if d.state <> 'approved' then$a$,
     $b$  -- the withdrawal mirrors its bill: the tax of one of them alone would stay in the return
  if public.purchase_withdrawal_json(d.id) is not null then
    perform public.refuse('DKD01', '{"state": "withdrawn"}'::jsonb, 'this bill was withdrawn: the tax is stated on the invoice that took its place');
  end if;
  if d.state <> 'approved' then$b$),
    ('public.kpi_vendor_quality(uuid, text, text)', $a$'kind', d.kind,$a$, $b$'kind', case when d.gives_way_to is null then d.kind else 'withdrawal' end,$b$),
    ('public.kpi_vendor_quality(uuid, text, text)', $a$where kind <> 'credit_note')$a$, $b$where kind not in ('credit_note', 'withdrawal'))$b$),
    ('public.kpi_vendor_quality(uuid, text, text)', $a$o.state <> 'cancelled' and d.state = 'approved'$a$,
     $b$o.state <> 'cancelled' and d.state = 'approved'
       -- a withdrawn bill was never to be paid
       and public.purchase_withdrawal_json(d.id) is null$b$),
    ('public.accounting_source_snapshot_v1(uuid, date, date)', $a$              order by d.id) from pur d), '[]'::jsonb),$a$,
     $b$              || coalesce((
                  -- both sides of a withdrawal say so, from the period of the withdrawal on: what an export of an earlier
                  -- period was made from stays as it was
                  select jsonb_build_object('withdrawal', jsonb_build_object('id', x.id, 'date', x.original_date, 'bill_id', x.original_document_id,
                                            'invoice_id', x.gives_way_to, 'invoice_reference', x.original_reference))
                    from ws, public.purchase_documents x
                   where x.workspace_id = ws.id and x.gives_way_to is not null
                     and x.original_document_id = case when d.gives_way_to is null then d.id else d.original_document_id end
                     and public.purchase_day(x, ws.tz) <= p_to), '{}'::jsonb)
              order by d.id) from pur d), '[]'::jsonb),$b$)
  ) x(fn, old_text, new_text)
  loop
    v := pg_temp.anchor_replace(pg_get_functiondef(k.fn::regprocedure), k.old_text, k.new_text);
    if v is null then raise exception '% is not as expected: %', k.fn, left(k.old_text, 60) using errcode = 'P0001'; end if;
    execute v;
  end loop;
end
$patch$;

select public.set_deskilo_schema_version(1456);
