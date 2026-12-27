-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_payment(p_workspace_id uuid, p_member_id uuid, p_amount_cents integer, p_note text DEFAULT ''::text, p_method text DEFAULT ''::text, p_paid_on date DEFAULT NULL::date, p_period text DEFAULT NULL::text, p_invoice_ids uuid[] DEFAULT NULL::uuid[], p_request_id uuid DEFAULT NULL::uuid)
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
  v_period text := coalesce(p_period, to_char(v_today, 'YYYY-MM'));
  v_claim uuid[];
  v_due bigint;
  v_payload jsonb;
  v_currency text;
  v_digest text;
  v_first public.events;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'P0001'; end if;
  if p_amount_cents <= 0 then raise exception 'amount must be positive' using errcode = 'P0001'; end if;
  -- #2137 -- or whoever holds issueInvoices, through a role.
  if v_actor.id <> p_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'issueInvoices')) then
    raise exception 'only admins record payments for others' using errcode = 'P0001';
  end if;
  -- The method is a word of the governed list (payment_method_ids, the app's PaymentMethod words); '' or none: not
  -- said (an older app's). The length is checked first, as it always was; the list after a repeated request, which
  -- answers the declaration it made.
  if p_method is not null and length(p_method) > 32 then raise exception 'method too long' using errcode = 'P0001'; end if;
  -- A request id names one confirmation: a repeat after a lost answer is the first declaration,
  -- answered before any other rule reads the invoices it names.
  if p_invoice_ids is not null then
    v_claim := array(select distinct x from unnest(p_invoice_ids) x where x is not null order by 1);
  end if;
  if p_request_id is not null then
    -- one JSON array: a NULL stays JSON null and a '|' is escaped, so no two different requests share a digest
    v_digest := md5(jsonb_build_array(p_member_id, p_amount_cents, p_note, p_method, p_paid_on, p_period, v_claim)::text);
    perform pg_advisory_xact_lock(hashtextextended(p_workspace_id::text || ':' || v_actor.id::text || ':' || p_request_id::text, 0));
    select * into v_first from public.events e
     where e.workspace_id = p_workspace_id and e.type = 'payment' and e.actor_member_id = v_actor.id
       and e.payload ->> 'request_id' = p_request_id::text;
    if v_first.id is not null then
      if v_first.payload ->> 'request_digest' is distinct from v_digest then
        raise exception 'this request id was used for another payment' using errcode = 'DKC15';
      end if;
      return v_first.id;
    end if;
  end if;
  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    raise exception 'unknown payment method' using errcode = 'P0001';
  end if;
  -- #3556 — a claim is of one month: the payment's period is theirs.
  if p_invoice_ids is not null then
    -- One open claim per invoice: locked by id before the check (DKC06),
    -- only this member's invoices of this business: nobody waits on, or
    -- holds, another's rows.
    perform 1 from public.invoices i
     where i.id = any (v_claim) and i.workspace_id = p_workspace_id and public.member_pays_for(p_member_id, i.member_id)
     order by i.id for update;
    -- #3556 — the payment's currency, as it stands at declaration: the
    -- approval applies by this one.
    select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
    perform public.check_payment_claim(p_workspace_id, p_member_id, v_claim, p_period, v_currency);
    select min(i.period) into v_period from public.invoices i where i.id = any (v_claim);
    select sum(public.invoice_still_due_cents(x)) into v_due from unnest(v_claim) x;
    if p_amount_cents <> v_due then
      raise exception 'a payment of these invoices is what they still owe (% in minor units), not %', v_due, p_amount_cents
        using errcode = 'DKC07';
    end if;
  end if;
  if v_period !~ '^[0-9]{4}-[0-9]{2}$' then raise exception 'invalid period' using errcode = 'P0001'; end if;
  -- Money cannot have moved after the business's own today.
  if v_paid_on > v_today then
    raise exception 'payment date is in the future' using errcode = 'P0001';
  end if;
  v_payload := jsonb_build_object(
      'amount_cents', p_amount_cents,
      'note', p_note,
      'method', p_method,
      'paid_on', v_paid_on,
      'period', v_period);
  if p_request_id is not null then
    v_payload := v_payload || jsonb_build_object('request_id', p_request_id, 'request_digest', v_digest);
  end if;
  if v_claim is not null then
    -- What the owner reads when deciding: each claimed invoice by number.
    v_payload := v_payload || jsonb_build_object('currency', v_currency, 'claim', (
      select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number)
                       order by i.issued_at nulls last, i.number)
        from public.invoices i where i.id = any (v_claim)));
  end if;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'payment', 'submitted', v_actor.id, p_member_id,
    v_payload,
    'pending'
  ) returning id into v_event_id;
  -- confirmed at once for a person without a login, unless somebody else has to decide it
  perform public.settle_recorded_event(v_event_id);
  return v_event_id;
end;
$function$
