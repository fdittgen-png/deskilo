-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_standalone_payment_v1(p_workspace_id uuid, p_financial_subject_id uuid, p_amount_cents integer, p_note text, p_method text, p_paid_on date, p_invoice_ids uuid[], p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_event_id uuid;
  v_today date := public.workspace_today(p_workspace_id);
  v_paid_on date := coalesce(p_paid_on, v_today);
  v_claim uuid[];
  v_due bigint;
  v_payload jsonb;
  v_currency text;
  v_digest text;
  v_first public.events;
  v_grant uuid;
  v_actor_id uuid;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  -- #4165 -- a billing-access grant holder (0910) declares a payment of their subject's invoices without being a
  -- member: the event's actor is then the subject itself, and the payload names the grant that declared it.
  if p_financial_subject_id is distinct from v_actor.id then
    select g.id into v_grant from public.billing_access_grants g
     where g.workspace_id = p_workspace_id and g.financial_subject_id = p_financial_subject_id
       and g.principal_user_id = auth.uid() and g.revoked_at is null and auth.uid() is not null;
  end if;
  if v_actor.id is null and v_grant is null then
    perform public.refuse('DKC02', jsonb_build_object('reason', 'not_your_subject'), 'not an active member');
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    perform public.refuse('DKC07', jsonb_build_object('reason', 'not_positive'), 'amount must be positive');
  end if;
  if p_financial_subject_id is distinct from v_actor.id and v_grant is null and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKC02', jsonb_build_object('reason', 'not_your_subject'), 'only admins record payments for others');
  end if;
  v_actor_id := case when v_grant is not null then p_financial_subject_id else v_actor.id end;
  if not exists (select 1 from public.members m
                  where m.id = p_financial_subject_id and m.workspace_id = p_workspace_id) then
    raise exception 'an invoice of this payment is not one of yours to pay' using errcode = 'DKC02';
  end if;
  if p_method is not null and length(p_method) > 32 then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'method_too_long'), 'method too long');
  end if;
  if p_request_id is null then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'request_id_missing'), 'a standalone payment names its request id');
  end if;
  if coalesce(cardinality(p_invoice_ids), 0) > 0 then
    v_claim := array(select distinct x from unnest(p_invoice_ids) x where x is not null order by 1);
  end if;
  -- One request id, one declaration, as record_payment: the 'standalone' tag keeps its digest apart from a monthly one.
  v_digest := md5(jsonb_build_array('standalone', p_financial_subject_id, p_amount_cents, p_note, p_method, p_paid_on, v_claim)::text);
  perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text || ':' || v_actor_id::text || ':' || p_request_id::text, 0));
  select * into v_first from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'payment' and e.actor_member_id = v_actor_id
     and e.payload ->> 'request_id' = p_request_id::text;
  if v_first.id is not null then
    if v_first.payload ->> 'request_digest' is distinct from v_digest then
      raise exception 'this request id was used for another payment' using errcode = 'DKC15';
    end if;
    return v_first.id;
  end if;
  -- the method is a word of the governed list, or none, as record_payment's
  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'method_unknown'), 'unknown payment method');
  end if;
  if v_paid_on > v_today then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'paid_on_future'), 'payment date is in the future');
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if v_claim is not null then
    perform 1 from public.invoices i
     where i.id = any (v_claim) and i.workspace_id = p_workspace_id and public.member_pays_for(p_financial_subject_id, i.member_id)
     order by i.id for update;
    perform public.check_standalone_payment_claim(p_workspace_id, p_financial_subject_id, v_claim, v_currency);
    select sum(public.invoice_still_due_cents(x)) into v_due from unnest(v_claim) x;
    if p_amount_cents <> v_due then
      raise exception 'a payment of these invoices is what they still owe (% in minor units), not %', v_due, p_amount_cents
        using errcode = 'DKC07';
    end if;
  end if;
  v_payload := jsonb_build_object(
      'amount_cents', p_amount_cents,
      'note', coalesce(p_note, ''),
      'method', coalesce(p_method, ''),
      'paid_on', v_paid_on,
      'period', to_char(v_paid_on, 'YYYY-MM'),
      'allocation_mode', 'explicit',
      'currency', v_currency,
      'request_id', p_request_id,
      'request_digest', v_digest);
  if v_claim is not null then
    v_payload := v_payload || jsonb_build_object('claim', (
      select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number)
                       order by i.issued_at nulls last, i.number)
        from public.invoices i where i.id = any (v_claim)));
  end if;
  if v_grant is not null then
    v_payload := v_payload || jsonb_build_object('billing_grant_id', v_grant);
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'payment', 'submitted', v_actor_id, p_financial_subject_id, v_payload, 'pending')
  returning id into v_event_id;
  -- as record_payment; what the holder of a billing access declares is for the business to confirm
  if v_grant is null then
    perform public.settle_recorded_event(v_event_id);
  end if;
  return v_event_id;
end;
$function$
