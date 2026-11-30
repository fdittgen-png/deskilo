-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settlement_poll_finish_v1(p_workspace_id uuid, p_provider text, p_lease_token uuid, p_result jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- Mollie refusing the key stays refused until someone changes it.
  c_after_refusal constant interval := interval '24 hours';
  -- A transient failure: the first retry, doubled per failure in a row, up to
  -- the bound.
  c_first_retry constant interval := interval '5 minutes';
  c_longest_retry constant interval := interval '6 hours';
  v_row public.provider_settlement_polls;
  v_kind text := p_result -> 'failure' ->> 'kind';
  v_complete boolean := coalesce((p_result ->> 'complete')::boolean, false);
begin
  if p_result is null or jsonb_typeof(p_result) <> 'object' then
    raise exception 'a result is required' using errcode = '22023';
  end if;
  if v_kind is not null and v_kind not in ('refused', 'unreachable', 'record_failed') then
    raise exception 'unknown failure %', v_kind using errcode = '22023';
  end if;
  select * into v_row from public.provider_settlement_polls
   where workspace_id = p_workspace_id and provider = p_provider
   for update;
  if not found or v_row.lease_token is distinct from p_lease_token then
    return false;
  end if;
  update public.provider_settlement_polls
     set lease_token = null,
         lease_until = null,
         backfilled = backfilled or (v_kind is null and v_complete),
         continuation = case when v_kind is null and v_complete then null
                             else nullif(p_result ->> 'continuation', '') end,
         failures = case when v_kind is null then 0 else failures + 1 end,
         last_success_at = case when v_kind is null then now() else last_success_at end,
         last_error = case when v_kind is null then null else p_result -> 'failure' end,
         last_result = p_result - 'failure',
         next_attempt_at = case
           when v_kind is null then null
           when v_kind = 'refused' then now() + c_after_refusal
           else now() + least(c_longest_retry, c_first_retry * power(2, least(failures, 16))::integer)
         end
   where workspace_id = p_workspace_id and provider = p_provider;
  return true;
end;
$function$
