-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_claim_offered_v1(p_device_id uuid, p_secret text, p_offer_nonce text, p_firmware text, p_protocol text, p_claim_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text;
  v_nonce_hash text;
  v_row public.till_terminal_codes;
  v_terminal public.till_terminals;
begin
  if p_protocol is distinct from 'v1' then
    return jsonb_build_object('ok', false, 'reason', 'protocol_unsupported');
  end if;
  if p_device_id is null or p_claim_request_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$'
     or coalesce(p_offer_nonce, '') !~ '^[0-9a-f]{32}$' or coalesce(p_firmware, '') !~ '^[!-~]{1,40}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  v_hash := encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex');
  v_nonce_hash := encode(extensions.digest(decode(p_offer_nonce, 'hex'), 'sha256'), 'hex');
  -- a board that is connected is told where it stands; it claims nothing new until its owner removes it
  select * into v_terminal from public.till_terminals d
   where d.device_id = p_device_id and d.secret_hash = v_hash and d.status <> 'revoked'
   order by (d.status = 'paired') desc, d.claimed_at desc limit 1;
  if v_terminal.id is not null then
    return jsonb_build_object('ok', true, 'status', v_terminal.status, 'terminal_id', v_terminal.id);
  end if;
  -- codes open for this board in more than one business: none is the board's to choose
  if (select count(distinct c.workspace_id) from public.till_terminal_codes c
       where c.device_id = p_device_id and c.claimed_at is null and c.cancelled_at is null
         and c.expires_at > now() and c.attempts_left > 0) > 1 then
    return jsonb_build_object('ok', true, 'status', 'none');
  end if;
  -- the code given for this board, bound to this secret and made from the QR the board shows now
  select * into v_row from public.till_terminal_codes c
   where c.device_id = p_device_id and c.secret_hash = v_hash and c.offer_nonce_hash = v_nonce_hash
     and c.claimed_at is null and c.cancelled_at is null and c.expires_at > now() and c.attempts_left > 0
   order by c.created_datetime desc, c.id limit 1 for update;
  if v_row.id is null then
    return jsonb_build_object('ok', true, 'status', 'none');
  end if;
  if not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  end if;
  if not exists (select 1 from public.counter_tills t
                  where t.workspace_id = v_row.workspace_id and t.id = v_row.till_id and t.active) then
    return jsonb_build_object('ok', false, 'reason', 'scope_mismatch');
  end if;
  if exists (select 1 from public.till_terminals d
              where d.device_id = p_device_id and d.secret_hash = v_hash and d.status <> 'revoked'
                and d.pending_payment is not null and (d.workspace_id <> v_row.workspace_id or d.till_id <> v_row.till_id)) then
    return jsonb_build_object('ok', false, 'reason', 'pending_payment');
  end if;
  insert into public.till_terminals
    (workspace_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, code_id)
  values (v_row.workspace_id, v_row.till_id, p_device_id, v_row.board_profile, v_row.fingerprint, p_firmware,
          p_protocol, v_hash, v_row.id)
  returning * into v_terminal;
  update public.till_terminal_codes
     set claimed_at = now(), claim_request_id = p_claim_request_id, claim_secret_hash = v_hash,
         terminal_id = v_terminal.id
   where id = v_row.id;
  return jsonb_build_object('ok', true, 'status', v_terminal.status, 'terminal_id', v_terminal.id);
end;
$function$
