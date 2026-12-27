-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_order_payment_v1(p_workspace_id uuid, p_order_id uuid, p_amount_cents integer, p_method text, p_paid_on date, p_note text, p_request_id uuid, p_deposit_vat_minor bigint DEFAULT NULL::bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid;
  v_o public.customer_orders;
  v_first public.customer_order_payments;
  v_rev public.customer_order_revisions;
  v_left bigint;
  v_event uuid;
  v_shown jsonb;
  v_ledger uuid;
begin
  -- the right to issue, before anything is told of the order
  v_actor := (public.customer_order_actor(p_workspace_id)).id;
  -- under the order's lock: two payments of one order are counted one after the other
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;

  select * into v_first from public.customer_order_payments p
   where p.workspace_id = p_workspace_id and p.request_id = p_request_id;
  if v_first.event_id is not null then
    -- a payment knows its request by who recorded it: another member's request of the same id would record a second one
    if v_first.order_id <> v_o.id or not exists (
         select 1 from public.customer_order_advances(v_o) a
          where a.event_id = v_first.event_id and a.actor_member_id = v_actor) then
      raise exception 'this request id was used for another payment' using errcode = 'DKC15';
    end if;
    -- answers the first payment, or refuses other words under its request
    return public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                               p_paid_on, null, p_request_id);
  end if;

  if v_o.order_type = 'return' then
    raise exception 'a return order is not paid' using errcode = 'DKQ11';
  end if;
  if v_o.status <> 'confirmed' or exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'only a confirmed order without an invoice takes a payment in advance' using errcode = 'DKQ03';
  end if;
  -- the revision in force, also while an amendment is open: the money came in for what was confirmed
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  -- a payment is in the business's currency, and an amount is never converted
  if upper(public.customer_order_revision_currency(v_rev))
     is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id) then
    raise exception 'the order is in another currency than the business takes payments in'
      using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- the money of an asked deposit is recorded on its own invoice: never a second document for the same money
  perform public.order_deposit_unpaid_refused(v_o);
  v_left := greatest(coalesce((v_rev.frozen #>> '{totals,total_cents}')::bigint, 0)
                     - public.customer_order_prepaid_minor(v_o), 0);
  if p_amount_cents > v_left then
    raise exception 'the payments of an order do not pass its total' using errcode = 'DKC18', detail = v_left::text;
  end if;

  if p_deposit_vat_minor is not null then
    v_shown := public.order_deposit_worked(v_o, p_amount_cents, v_actor);
    if v_shown ->> 'state' <> 'made' or (v_shown ->> 'vat_minor')::bigint <> p_deposit_vat_minor then
      perform public.refuse('DKQ02', jsonb_build_object('vat_minor', v_shown -> 'vat_minor'), 'the VAT of the deposit invoice changed since it was shown');
    end if;
  end if;

  v_event := public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                                 p_paid_on, null, p_request_id);
  insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id)
  values (p_workspace_id, v_o.id, v_event, p_request_id)
  on conflict do nothing;
  -- the same request sent for two orders at once: the second finds the payment linked to the first
  if not found then
    raise exception 'this request id was used for another payment' using errcode = 'DKC15';
  end if;
  -- confirmed at once: its deposit invoice is made now; one that waits gets it with its confirmation
  select le.id into v_ledger from public.ledger_entries le
   where le.event_id = v_event and le.kind = 'credit' and le.category = 'payment';
  if v_ledger is not null then perform public.order_deposit_make(v_ledger); end if;
  return v_event;
end;
$function$
