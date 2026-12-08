-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_claim_offered_v1(p_device_id uuid, p_secret text, p_firmware text, p_protocol text, p_claim_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_hash text;
  v_row public.till_terminal_codes;
  v_terminal public.till_terminals;
begin
  if p_protocol is distinct from 'v1' then
    return jsonb_build_object('ok', false, 'reason', 'protocol_unsupported');
  end if;
  if p_device_id is null or p_claim_request_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$'
     or coalesce(p_firmware, '') !~ '^[!-~]{1,40}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  v_hash := encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex');
  -- a code given for this board and this secret that was already claimed: where that connection stands
  select * into v_row from public.till_terminal_codes c
   where c.device_id = p_device_id and c.secret_hash = v_hash and c.claimed_at is not null
     and c.claim_secret_hash = v_hash
   order by c.claimed_at desc limit 1;
  if v_row.id is not null then
    select * into v_terminal from public.till_terminals where id = v_row.terminal_id;
    if v_terminal.id is not null and v_terminal.status <> 'revoked'
       and not exists (select 1 from public.till_terminal_codes o
                        where o.device_id = p_device_id and o.secret_hash = v_hash and o.claimed_at is null
                          and o.cancelled_at is null and o.expires_at > now() and o.attempts_left > 0
                          and o.created_datetime > v_row.claimed_at) then
      return jsonb_build_object('ok', true, 'status', v_terminal.status, 'terminal_id', v_terminal.id);
    end if;
  end if;
  -- the newest open code given for this board, whatever secret it was bound to: a wrong secret spends one attempt
  select * into v_row from public.till_terminal_codes c
   where c.device_id = p_device_id and c.claimed_at is null and c.cancelled_at is null
     and c.expires_at > now() and c.attempts_left > 0
   order by c.created_datetime desc, c.id limit 1 for update;
  if v_row.id is null then
    return jsonb_build_object('ok', true, 'status', 'none');
  end if;
  if v_row.offer_polled_at is not null and v_row.offer_polled_at > now() - interval '2 seconds' then
    return jsonb_build_object('ok', false, 'reason', 'rate_limited');
  end if;
  update public.till_terminal_codes set offer_polled_at = now() where id = v_row.id;
  if v_row.secret_hash <> v_hash then
    update public.till_terminal_codes set attempts_left = attempts_left - 1 where id = v_row.id;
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
