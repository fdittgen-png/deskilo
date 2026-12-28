-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_make(p_ledger_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ledger public.ledger_entries;
  v_link public.customer_order_payments;
  v_o public.customer_orders;
  v_actor public.members;
  v_invoice uuid;
  v_event uuid;
  v_message text;
  v_detail text;
  v_at timestamptz;
begin
  select p.* into v_link from public.customer_order_payments p join public.ledger_entries le on le.event_id = p.event_id
   where le.id = p_ledger_id and le.kind = 'credit' and le.category = 'payment';
  if v_link.event_id is null then return jsonb_build_object('state', 'none'); end if;
  -- the order first: whoever confirms holds only the payment's event, which nobody waits for while holding an order
  select * into v_o from public.customer_orders o where o.id = v_link.order_id for update;
  select d.invoice_id into v_invoice from public.customer_quote_deposits d where d.payment_ledger_id = p_ledger_id;
  if v_invoice is not null then return jsonb_build_object('state', 'made', 'invoice_id', v_invoice); end if;
  select * into v_ledger from public.ledger_entries le where le.id = p_ledger_id for update;
  if not public.order_deposit_applies(v_o)
     or not exists (select 1 from public.customer_order_advances(v_o) a where a.payment_id = p_ledger_id and a.left_minor = v_ledger.amount_cents) then
    return jsonb_build_object('state', 'none');
  end if;
  select m.* into v_actor from public.members m join public.customer_order_advances(v_o) a on a.actor_member_id = m.id
   where a.event_id = v_link.event_id;
  begin
    v_invoice := public.order_deposit_issue(v_o, v_actor, v_ledger.amount_cents, p_ledger_id, v_ledger.occurred_on);
  exception when sqlstate 'DKI01' then
    get stacked diagnostics v_message = message_text, v_detail = pg_exception_detail;
    if v_message <> 'invoice_essentials_missing' then raise; end if;
    update public.customer_order_payments set deposit_missing = v_detail where event_id = v_link.event_id;
    return jsonb_build_object('state', 'missing', 'missing', to_jsonb(string_to_array(v_detail, ',')));
  end;
  update public.customer_order_payments set deposit_missing = null where event_id = v_link.event_id and deposit_missing is not null;
  perform public.match_invoice_part(v_actor, v_invoice, p_ledger_id, 'exact', '', v_ledger.amount_cents, null);
  -- the money was confirmed already: assigning it to its own deposit invoice asks nobody a second time. As at the till, the
  -- decision is kept in the history: it is the one of who confirmed the payment, or of who recorded one that nobody had to confirm
  select p.event_id into v_event from public.invoice_match_payments p where p.invoice_id = v_invoice and p.payment_ledger_id = p_ledger_id;
  perform public.counter_invoice_part_confirm(v_event, coalesce((
    select d.member_id from public.event_decisions d
     where d.event_id = v_link.event_id and d.decision = 'accept' and d.member_id is not null order by d.decided_at desc, d.id limit 1), v_actor.id));
  -- the VAT falls due on the day the money came in, which the return reads from the assignment; where the books of that day
  -- are closed it stays in the open period, as any payment that is assigned late
  select (v_ledger.occurred_on + time '12:00') at time zone w.timezone into v_at from public.workspaces w
   where w.id = v_o.workspace_id and v_ledger.occurred_on < public.workspace_today(w.id)
     and not public.book_period_closed(w.id, v_ledger.occurred_on);
  if v_at is not null then
    update public.invoice_match_payments set matched_at = v_at where invoice_id = v_invoice and payment_ledger_id = p_ledger_id;
    update public.invoice_matches set matched_at = v_at where invoice_id = v_invoice;
  end if;
  return jsonb_build_object('state', 'made', 'invoice_id', v_invoice);
end
$function$
