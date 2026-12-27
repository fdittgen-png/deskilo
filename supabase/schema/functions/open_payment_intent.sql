-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_payment_intent(p_workspace_id uuid, p_member_id uuid, p_provider text, p_period text, p_amount_cents integer, p_currency text, p_request_id uuid DEFAULT NULL::uuid, p_invoice_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS TABLE(id uuid, reference text, status text, order_id text, created_at timestamp with time zone, reused boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := gen_random_uuid();
  v_ref text;
  v_ws_currency text;
  v_me public.members;
  v_old public.payment_intents;
  v_claim uuid[];
  v_due bigint;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- 0393 (#1917, #1974): automatic collection is a feature. With
  -- onlinePayments off no new payment is opened; a payment already open
  -- is still settled by its provider (servicing it).
  if not public.feature_operation_allowed(p_workspace_id, 'onlinePayments', 'accept_new') then
    raise exception 'online payments are off in this workspace' using errcode = 'P0001';
  end if;
  if p_member_id <> v_me.id and not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'a payment is opened for yourself, or by whoever issues the invoices' using errcode = 'P0001';
  end if;
  select upper(currency_code) into v_ws_currency from public.workspaces where public.workspaces.id = p_workspace_id;
  if v_ws_currency is null then raise exception 'unknown workspace' using errcode = 'P0001'; end if;
  if upper(coalesce(p_currency, '')) <> v_ws_currency then
    raise exception 'a payment is taken in the workspace currency (%), not %', v_ws_currency, p_currency using errcode = 'P0001';
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    raise exception 'a payment intent needs a positive amount' using errcode = 'P0001';
  end if;
  -- #3556 — the claim, in one canonical order: a retry names the same set.
  if p_invoice_ids is not null then
    v_claim := array(select distinct x from unnest(p_invoice_ids) x where x is not null order by 1);
  end if;

  if p_request_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('payment_request:' || p_workspace_id::text || ':' || p_request_id::text, 0));
    select * into v_old from public.payment_intents i
      where i.workspace_id = p_workspace_id and i.request_id = p_request_id;
    if found then
      if v_old.member_id <> p_member_id or v_old.provider <> p_provider
         or v_old.period <> p_period or v_old.amount_cents <> p_amount_cents
         or upper(v_old.currency) <> v_ws_currency
         or v_old.claimed_invoice_ids is distinct from v_claim then
        raise exception 'payment request conflict: this request id was opened with another payment' using errcode = 'P0001';
      end if;
      -- #3556 — a payment whose claim was withdrawn is not sent again: its
      -- invoices may be in another payment by now.
      if v_old.claim_withdrawn_at is not null then
        raise exception 'the invoices of this payment were withdrawn: a new payment names them again'
          using errcode = 'DKC12';
      end if;
      return query select v_old.id, v_old.reference, v_old.status, v_old.order_id, v_old.created_at, true;
      return;
    end if;
  end if;

  if v_claim is not null then
    -- #3556 — one open claim per invoice: the invoices locked by id (the
    -- #3671 order) before the check, so a second payment naming one of
    -- them waits for the first and then meets it (DKC06).
    perform 1 from public.invoices i
     where i.id = any (v_claim) and i.workspace_id = p_workspace_id and public.member_pays_for(p_member_id, i.member_id)
     order by i.id for update;
    perform public.check_payment_claim(p_workspace_id, p_member_id, v_claim, p_period, v_ws_currency);
    select sum(public.invoice_still_due_cents(x)) into v_due from unnest(v_claim) x;
    if p_amount_cents <> v_due then
      raise exception 'a payment of these invoices is what they still owe (% in minor units), not %', v_due, p_amount_cents
        using errcode = 'DKC07';
    end if;
  end if;

  v_ref := public.next_document_number(p_workspace_id, 'payment');
  insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency, reference, request_id, claimed_invoice_ids)
  values (v_id, p_workspace_id, p_member_id, p_provider, 'pending:' || v_id::text, p_period, p_amount_cents, v_ws_currency, v_ref, p_request_id, v_claim);
  return query select i.id, i.reference, i.status, i.order_id, i.created_at, false
    from public.payment_intents i where i.id = v_id;
end;
$function$
