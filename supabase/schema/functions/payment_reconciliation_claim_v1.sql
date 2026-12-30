-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_reconciliation_claim_v1(p_lease_seconds integer, p_run_started timestamp with time zone, p_limit integer, p_with_adjustments boolean DEFAULT false)
 RETURNS TABLE(workspace_id uuid, lease_token uuid, intents jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_ws uuid;
  v_token uuid := gen_random_uuid();
  v_ids uuid[];
begin
  if p_lease_seconds is null or p_lease_seconds < 1 or p_run_started is null
     or p_limit is null or p_limit < 1 then
    raise exception 'a lease, the run''s start and a limit are required' using errcode = 'DK409';
  end if;
  insert into public.payment_reconciliation_state (workspace_id)
  select distinct i.workspace_id from public.payment_intents i
   where i.status = 'created' and not public.business_at_rest(i.workspace_id)
  union
  select a.workspace_id from public.payment_adjustments a
   where p_with_adjustments and a.state = 'open' and not public.business_at_rest(a.workspace_id)
  on conflict do nothing;
  select s.workspace_id into v_ws
    from public.payment_reconciliation_state s
   where (s.lease_until is null or s.lease_until < now())
     and (s.last_attempt_at is null or s.last_attempt_at < p_run_started) and not public.business_at_rest(s.workspace_id)
     and exists (select 1 from public.payment_reconciliation_due(s.workspace_id, p_with_adjustments))
   order by s.last_attempt_at nulls first, s.workspace_id
   limit 1
   for update of s skip locked;
  if v_ws is null then
    return;
  end if;
  select array_agg(d.intent_id order by d.last_checked_at nulls first, d.created_at, d.intent_id)
    into v_ids
    from (select * from public.payment_reconciliation_due(v_ws, p_with_adjustments)
           order by last_checked_at nulls first, created_at, intent_id
           limit p_limit) d;
  update public.payment_reconciliation_state
     set last_unfinished_at = case when lease_token is not null then now() else last_unfinished_at end,
         last_error = case when lease_token is not null then 'unfinished' else last_error end,
         lease_token = v_token,
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_attempt_at = now(),
         claimed = v_ids
   where workspace_id = v_ws;
  return query
  select v_ws, v_token, coalesce(jsonb_agg(jsonb_build_object(
           'id', i.id, 'provider', i.provider, 'order_id', i.order_id,
           'amount_cents', i.amount_cents, 'currency', i.currency, 'reference', i.reference,
           -- a PayPal order that answers not-found may be ended now ...
           'gone_may_end', i.provider = 'paypal' and i.created_at < now() - public.payment_paypal_gone_after(),
           -- ... if this job saw it created or approved under these credentials
           'seen_state', c.seen_state, 'seen_client', c.seen_client,
           -- an approval is captured by the job only inside the lifetime
           'may_capture', i.created_at > now() - public.payment_open_lifetime(i.provider))
           -- what is asked: the payment itself, or its refunds and disputes by the number the provider gave the payment
           || case when p_with_adjustments then jsonb_build_object('capture_id', i.capture_id,
                'ask', case when i.status = 'created' then 'payment' else 'adjustments' end) else '{}'::jsonb end
           order by array_position(v_ids, i.id)), '[]'::jsonb)
    from public.payment_intents i
    left join public.payment_reconciliation_checks c on c.intent_id = i.id
   where i.id = any (v_ids);
end;
$function$
