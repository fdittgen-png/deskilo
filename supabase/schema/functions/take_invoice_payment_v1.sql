-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_invoice_payment_v1(p_workspace_id uuid, p_invoice_id uuid, p_amount_cents integer, p_method text, p_paid_on date, p_note text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_today date := public.workspace_today(p_workspace_id);
  v_paid_on date := coalesce(p_paid_on, v_today);
  v_note text := btrim(coalesce(p_note, ''));
  v_currency text;
  v_digest text;
  v_done jsonb;
  v_invoice public.invoices;
  v_blocker text;
  v_due bigint;
  v_part int;
  v_event public.events;
  v_waits boolean;
  v_waiting uuid;
  v_ledger uuid;
begin
  perform public.mcp_require_native();
  v_actor := public.issuing_member(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'request_id_missing'), 'a payment names its request id');
  end if;
  -- One request id, one payment: the same request again is answered as before, with other values it is refused.
  v_digest := md5(jsonb_build_array(p_invoice_id, p_amount_cents, p_method, p_paid_on, p_note)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'take_invoice_payment', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    perform public.refuse('DKC07', jsonb_build_object('reason', 'not_positive'), 'amount must be positive');
  end if;
  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'method_unknown'), 'unknown payment method');
  end if;
  if v_paid_on > v_today then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'paid_on_future'), 'payment date is in the future');
  end if;
  -- Locked before its amount due is read: a second payment at the same moment waits and reads what the first one left.
  select * into v_invoice from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_invoice.id is null then
    raise exception 'unknown invoice' using errcode = 'DKB02';
  end if;
  v_blocker := public.invoice_match_blocker(p_invoice_id);
  if v_blocker is not null then
    raise exception 'this invoice takes no payment: %', v_blocker
      using errcode = case v_blocker when 'voided' then 'DKI03' when 'settled' then 'DKI04' else 'DKI06' end;
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if upper(v_invoice.currency) is distinct from v_currency then
    raise exception 'a payment in % does not settle an invoice in %', v_currency, v_invoice.currency using errcode = 'DKC11';
  end if;
  v_due := public.invoice_still_due_cents(p_invoice_id);
  v_part := least(v_due, p_amount_cents)::int;

  -- The payment is an event like every recorded payment: it holds the way it was paid, and its credit is booked from it.
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'payment', 'submitted', v_actor.id, v_invoice.member_id, jsonb_build_object(
            'amount_cents', p_amount_cents, 'note', v_note, 'method', coalesce(p_method, ''), 'paid_on', v_paid_on,
            'period', to_char(v_paid_on, 'YYYY-MM'), 'allocation_mode', 'explicit', 'currency', v_currency), 'pending')
  returning * into v_event;
  if v_invoice.member_id = v_actor.id then
    -- One's own invoice: a second person decides, where there is one. An owner who is alone, or whose rule lets them
    -- validate their own, decides at once, and the decision is kept like any other.
    v_waits := not (public.request_decided_alone(v_event, v_actor.id) or exists (
      select 1 from public.effective_validation_policy(p_workspace_id, 'payment') r
       where v_actor.is_owner and r.owner_may_self_validate and r.required_count <= 1 and not coalesce(r.sequential, false)));
    if not v_waits then
      perform public.respond_to_event(v_event.id, true);
    end if;
  elsif public.settle_recorded_event(v_event.id) then
    v_waits := false;
  else
    v_waits := exists (select 1 from public.effective_validation_policy(p_workspace_id, 'payment'));
    if not v_waits then
      update public.events set status = 'confirmed', decided_at = public.business_now(p_workspace_id) where id = v_event.id;
      perform public.event_ledger_entry(v_event);
    end if;
  end if;

  if v_waits then
    -- Nothing is booked yet: the payment names its invoice and pays it once it is approved. An invoice that is already in
    -- a payment on its way is not put in a second one.
    if exists (select 1 from public.open_claim_invoices(p_workspace_id) o where o.invoice_id = p_invoice_id) then
      raise exception '% is already in another payment', v_invoice.number using errcode = 'DKC06';
    end if;
    update public.events set payload = payload || jsonb_build_object('claim', jsonb_build_array(
           jsonb_build_object('invoice_id', v_invoice.id, 'number', v_invoice.number)))
     where id = v_event.id;
    v_waiting := v_event.id;
  else
    select le.id into v_ledger from public.ledger_entries le where le.event_id = v_event.id;
    -- only the part that is due is matched: the rest of the payment stays on the customer's account
    perform public.match_invoice_part(v_actor, p_invoice_id, v_ledger,
      case when v_part = v_due then 'exact' else 'under_accepted' end,
      case when v_part < v_due and v_note = '' then 'Part of ' || v_invoice.number else v_note end, v_part);
    -- a rule for the payments of invoices: the match waits
    select e.id into v_waiting
      from public.invoice_match_payments p join public.events e on e.id = p.event_id
     where p.payment_ledger_id = v_ledger and p.invoice_id = p_invoice_id and e.status = 'pending';
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'take_invoice_payment', v_digest, jsonb_build_object(
    'invoice_id', p_invoice_id, 'payment_id', v_ledger,
    'state', case when v_waiting is null then 'booked' else 'waiting' end, 'waiting_event_id', v_waiting,
    'matched_cents', v_part, 'due_after_cents', v_due - v_part, 'excess_cents', p_amount_cents - v_part, 'replayed', false));
end
$function$
