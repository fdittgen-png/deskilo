-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_lease_resolve_v1(p_device_id uuid, p_secret text, p_lease_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_proof record;
  v_lease public.till_terminal_leases;
begin
  select * into v_proof from public.till_terminal_proven(p_device_id, p_secret);
  if v_proof.reason is not null then return jsonb_build_object('ok', false, 'reason', v_proof.reason); end if;
  select * into v_lease from public.till_terminal_leases where lease_hash = coalesce(p_lease_hash, '') for update;
  if v_lease.id is null or v_lease.terminal_id <> (v_proof.terminal).id or v_lease.till_id <> (v_proof.terminal).till_id
     or v_lease.workspace_id <> (v_proof.terminal).workspace_id then
    return jsonb_build_object('ok', false, 'reason', 'scope_mismatch');
  end if;
  if v_lease.revoked_at is not null then
    return jsonb_build_object('ok', false, 'reason', case when v_lease.revoked_reason = 'expired' then 'operator_expired' else 'operator_revoked' end);
  end if;
  if v_lease.granted_at is null then
    return jsonb_build_object('ok', false, 'reason', case when v_lease.request_expires_at > now() then 'operator_pending' else 'operator_expired' end);
  end if;
  if v_lease.expires_at <= now() then
    update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'expired', token_ciphertext = null, token_nonce = null
     where id = v_lease.id;
    return jsonb_build_object('ok', false, 'reason', 'operator_expired');
  end if;
  if not exists (select 1 from public.members m where m.id = v_lease.member_id and m.user_id = v_lease.user_id and m.status = 'active')
     or not exists (select 1 from auth.sessions s where s.id = v_lease.auth_session_id and s.user_id = v_lease.user_id
                     and (s.not_after is null or s.not_after > now())) then
    update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
     where id = v_lease.id;
    return jsonb_build_object('ok', false, 'reason', 'operator_revoked');
  end if;
  update public.till_terminal_leases set last_used_at = now() where id = v_lease.id;
  return jsonb_build_object('ok', true, 'lease_id', v_lease.id, 'workspace_id', v_lease.workspace_id,
    'terminal_id', v_lease.terminal_id, 'till_id', v_lease.till_id, 'member_id', v_lease.member_id,
    'user_id', v_lease.user_id, 'auth_session_id', v_lease.auth_session_id, 'expires_at', v_lease.expires_at,
    'token_ciphertext', encode(v_lease.token_ciphertext, 'base64'), 'token_nonce', encode(v_lease.token_nonce, 'base64'));
end;
$function$
