-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settlement_poll_claim_v1(p_provider text, p_lease_seconds integer, p_run_started timestamp with time zone)
 RETURNS TABLE(workspace_id uuid, backfilled boolean, continuation text, lease_token uuid, api_key text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_ws uuid;
  v_token uuid := gen_random_uuid();
begin
  if p_provider is distinct from 'mollie' then
    raise exception 'unknown provider' using errcode = '22023';
  end if;
  if p_lease_seconds is null or p_lease_seconds < 1 or p_run_started is null then
    raise exception 'a lease and the run''s start are required' using errcode = '22023';
  end if;
  insert into public.provider_settlement_polls (workspace_id, provider)
  select c.workspace_id, c.provider from public.payment_credentials c
   where c.provider = p_provider and not public.business_at_rest(c.workspace_id) and coalesce(c.config ->> 'api_key', '') <> ''
  on conflict do nothing;
  select p.workspace_id into v_ws
    from public.provider_settlement_polls p
    join public.payment_credentials c on c.workspace_id = p.workspace_id and c.provider = p.provider
   where p.provider = p_provider
     and coalesce(c.config ->> 'api_key', '') <> ''
     and public.feature_effective(p.workspace_id, 'onlinePayments') and public.payment_provider_open(p.workspace_id, p_provider) and not public.business_at_rest(p.workspace_id)
     and (p.lease_until is null or p.lease_until < now())
     and (p.next_attempt_at is null or p.next_attempt_at <= now())
     and (p.last_attempt_at is null or p.last_attempt_at < p_run_started)
   order by p.last_attempt_at nulls first, p.workspace_id
   limit 1
   for update of p skip locked;
  if v_ws is null then
    return;
  end if;
  -- The key comes with the lease: no second read, and no race with a key
  -- removed in between.
  return query
  update public.provider_settlement_polls p
     set lease_token = v_token,
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_attempt_at = now()
    from public.payment_credentials c
   where p.workspace_id = v_ws and p.provider = p_provider
     and c.workspace_id = p.workspace_id and c.provider = p.provider
  returning p.workspace_id, p.backfilled, p.continuation, p.lease_token, c.config ->> 'api_key';
end;
$function$
