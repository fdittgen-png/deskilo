-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_claim_v1(p_code text, p_device_id uuid, p_secret_hash text, p_firmware text, p_protocol text, p_claim_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_code text := public.till_terminal_code_normal(p_code);
  v_row public.till_terminal_codes;
  v_terminal public.till_terminals;
begin
  if p_protocol is distinct from 'v1' then
    return jsonb_build_object('ok', false, 'reason', 'protocol_unsupported');
  end if;
  if v_code is null or p_device_id is null or p_claim_request_id is null
     or coalesce(p_secret_hash, '') !~ '^[0-9a-f]{64}$' or coalesce(p_firmware, '') !~ '^[!-~]{1,40}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  select * into v_row from public.till_terminal_codes
   where code_hash = encode(extensions.digest(v_code, 'sha256'), 'hex') for update;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  if v_row.claimed_at is not null then
    if v_row.claim_request_id = p_claim_request_id and v_row.claim_secret_hash = p_secret_hash
       and v_row.device_id = p_device_id then
      select * into v_terminal from public.till_terminals where id = v_row.terminal_id;
      return jsonb_build_object('ok', true, 'status', coalesce(v_terminal.status, 'revoked'), 'terminal_id', v_row.terminal_id);
    end if;
    return jsonb_build_object('ok', false, 'reason', 'pair_used');
  end if;
  if v_row.cancelled_at is not null or v_row.expires_at <= now() then
    return jsonb_build_object('ok', false, 'reason', 'pair_expired');
  end if;
  if v_row.attempts_left = 0 then
    return jsonb_build_object('ok', false, 'reason', 'pair_used');
  end if;
  if v_row.device_id <> p_device_id or p_secret_hash <> v_row.secret_hash then
    update public.till_terminal_codes set attempts_left = attempts_left - 1 where id = v_row.id;
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  if not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  end if;
  if not exists (select 1 from public.counter_tills t
                  where t.workspace_id = v_row.workspace_id and t.id = v_row.till_id and t.active) then
    return jsonb_build_object('ok', false, 'reason', 'scope_mismatch');
  end if;
  if exists (select 1 from public.till_terminals d
              where d.device_id = p_device_id and d.secret_hash = v_row.secret_hash and d.status <> 'revoked'
                and d.pending_payment is not null and (d.workspace_id <> v_row.workspace_id or d.till_id <> v_row.till_id)) then
    return jsonb_build_object('ok', false, 'reason', 'pending_payment');
  end if;
  insert into public.till_terminals
    (workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, code_id)
  values (v_row.workspace_id, v_row.till_id, p_device_id, v_row.board_profile, v_row.fingerprint, p_firmware,
          p_protocol, v_row.secret_hash, v_row.id)
  returning * into v_terminal;
  update public.till_terminal_codes
     set claimed_at = now(), claim_request_id = p_claim_request_id, claim_secret_hash = p_secret_hash,
         terminal_id = v_terminal.id
   where id = v_row.id;
  return jsonb_build_object('ok', true, 'status', v_terminal.status, 'terminal_id', v_terminal.id);
end;
$function$
