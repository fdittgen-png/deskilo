-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.pay_credited_bill_from_bank_line_v1(p_line_id uuid, p_obligation_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
