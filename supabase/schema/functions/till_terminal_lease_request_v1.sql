-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_lease_request_v1(p_device_id uuid, p_secret text, p_lease_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_proof record;
  v_until timestamptz;
begin
  select * into v_proof from public.till_terminal_proven(p_device_id, p_secret);
  if v_proof.reason is not null then return jsonb_build_object('ok', false, 'reason', v_proof.reason); end if;
  if coalesce(p_lease_hash, '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid'); end if;
  update public.till_terminal_leases
     set revoked_at = now(), revoked_reason = 'replaced', token_ciphertext = null, token_nonce = null
   where terminal_id = (v_proof.terminal).id and revoked_at is null;
  v_until := now() + make_interval(mins => least(15, greatest(1, coalesce((public.setting_value((v_proof.terminal).workspace_id, 'counter.terminal_pair_minutes') #>> '{}')::int, 5))));
  insert into public.till_terminal_leases (workspace_id, terminal_id, till_id, lease_hash, request_expires_at)
  values ((v_proof.terminal).workspace_id, (v_proof.terminal).id, (v_proof.terminal).till_id, p_lease_hash, v_until);
  return jsonb_build_object('ok', true, 'request_expires_at', v_until);
exception when unique_violation then
  return jsonb_build_object('ok', false, 'reason', 'pair_used');
end;
$function$
