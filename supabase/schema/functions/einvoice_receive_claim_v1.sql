-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_claim_v1(p_run uuid, p_lease_seconds integer)
 RETURNS TABLE(workspace_id uuid, lease_token uuid, config jsonb, read_position timestamp with time zone, search_cursor text, undelivered jsonb, server_now timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_state public.einvoice_receive_states;
  v_config jsonb;
  v_account text;
begin
  if p_run is null or p_lease_seconds is null or p_lease_seconds < 1 then
    raise exception 'a run and a lease are required' using errcode = 'DK409';
  end if;
  select s.* into v_state
    from public.einvoice_receive_states s
    left join public.einvoice_credentials c on c.workspace_id = s.workspace_id
   where s.receiving
     and (s.lease_until is null or s.lease_until < now())
     -- keys saved after the last attempt end the wait: the failure may be repaired
     and (s.next_attempt_at is null or s.next_attempt_at <= now() or c.updated_at > s.last_attempt_at)
     and s.last_run is distinct from p_run and not public.business_at_rest(s.workspace_id)
     and public.einvoice_receive_obstacle(s.workspace_id) is null
     and not public.einvoice_read_by_another(s.workspace_id)
   order by s.last_attempt_at nulls first, s.workspace_id
   limit 1
   for update of s skip locked;
  if v_state.workspace_id is null then return; end if;
  v_config := public.einvoice_credentials_resolved(v_state.workspace_id) -> 'config';
  v_account := encode(sha256(convert_to((v_config ->> 'base_url') || E'\n' || (v_config ->> 'client_id'), 'UTF8')), 'hex');
  return query
  update public.einvoice_receive_states s
     set lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_run = p_run,
         last_attempt_at = now(),
         account_hash = v_account,
         -- another account: nothing of what was read before says how far this one is read
         read_position = case when s.account_hash = v_account then s.read_position end,
         search_cursor = case when s.account_hash = v_account then s.search_cursor end,
         search_highest = case when s.account_hash = v_account then s.search_highest end,
         undelivered = case when s.account_hash = v_account then s.undelivered else '{}'::jsonb end
   where s.workspace_id = v_state.workspace_id
  returning s.workspace_id, s.lease_token, v_config, s.read_position, s.search_cursor, s.undelivered, now();
end;
$function$
