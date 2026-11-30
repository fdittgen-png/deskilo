-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_lease_grant_v1(p_terminal_id uuid, p_token_ciphertext bytea, p_token_nonce bytea, p_token_expires_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_terminal public.till_terminals;
  v_me uuid;
  v_session uuid;
  v_lease public.till_terminal_leases;
  v_until timestamptz;
begin
  select * into v_terminal from public.till_terminals where id = p_terminal_id;
  if v_terminal.id is null then
    perform public.refuse('DKL02', '{"reason": "terminal"}'::jsonb, 'no such till board');
  end if;
  v_me := public.command_actor(v_terminal.workspace_id, 'issueInvoices', 'counterEmbeddedTerminal',
    'only who sells in this business sells on its till boards', 'till boards are off in this business');
  if v_terminal.status <> 'paired' then
    perform public.refuse('DKL02', jsonb_build_object('reason', case v_terminal.status when 'revoked' then 'device_revoked' else 'pair_pending' end),
      'the till board is not connected');
  end if;
  v_session := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  if v_session is null or p_token_ciphertext is null or p_token_nonce is null or p_token_expires_at is null
     or octet_length(p_token_nonce) <> 12 or p_token_expires_at <= now() then
    perform public.refuse('DKL02', '{"reason": "operator_token"}'::jsonb, 'the sign-in cannot be handed to the board');
  end if;
  select * into v_lease from public.till_terminal_leases
   where terminal_id = v_terminal.id and revoked_at is null and granted_at is null and request_expires_at > now()
   order by requested_at desc limit 1 for update;
  if v_lease.id is null then
    perform public.refuse('DKL02', '{"reason": "no_request"}'::jsonb, 'the till board has not asked for a cashier');
  end if;
  v_until := least(p_token_expires_at,
    now() + make_interval(mins => least(60, greatest(1, coalesce((public.setting_value(v_terminal.workspace_id, 'counter.terminal_operator_minutes') #>> '{}')::int, 30)))));
  update public.till_terminal_leases
     set member_id = v_me, user_id = auth.uid(), auth_session_id = v_session, token_ciphertext = p_token_ciphertext,
         token_nonce = p_token_nonce, granted_at = now(), expires_at = v_until
   where id = v_lease.id;
  return jsonb_build_object('lease_id', v_lease.id, 'terminal_id', v_terminal.id, 'till_id', v_terminal.till_id,
                            'member_id', v_me, 'expires_at', v_until);
end;
$function$
