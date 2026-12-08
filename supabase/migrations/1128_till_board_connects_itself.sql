-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a nullable column; a new function for the board, the service role's only; till_terminal_status_v1 restated with the
--  board's purpose; a board of today never asks the new function and reads no new key)
--
-- #4734 -- a board without a touchscreen connects itself. The owner scans its QR code in Settings > Devices and presses
-- Connect, which gives a code bound to the board's id and to the sha256 of its secret, both read from the QR (0984). A
-- board with a keypad types that code (till_terminal_claim_v1); a board without one cannot, so while it shows its QR it
-- asks, with its secret, whether a code was given for it:
--   * till_terminal_claim_offered_v1 hashes the secret the board presents and looks for the newest code given for that
--     board and that hash that is neither used, withdrawn, expired nor spent; it claims it exactly as a typed code is
--     claimed (the same checks: the feature, an active till, a payment kept for another till). Only the board holding
--     the secret can: the QR shows the hash, never the secret.
--   * Anything else answers `none`, whatever the cause (no code, another board's code, a wrong secret), so the answer
--     says nothing about codes. A wrong secret for a board that has an open code spends one of that code's attempts,
--     as a wrong typed presentation does, until the code is used up.
--   * The same board asking again with its secret, after its answer was lost or it restarted, is told where its
--     connection stands; nothing is claimed twice.
--   * A board asks at most once every two seconds for a code given to it (offer_polled_at); a faster ask answers
--     `rate_limited` and spends nothing.
--   * till_terminal_status_v1 now names the board's purpose (a till, a price tag or a seat display), which the owner
--     chooses in the app: a board without a keypad shows what it is chosen for.

alter table public.till_terminal_codes add column offer_polled_at timestamptz;
-- audience: all row readers (no client role reads the codes; the board's functions are the service role's)

-- ── the board claims the code given for it ────────────────────────────────────────────────────────────────────
create or replace function public.till_terminal_claim_offered_v1(
  p_device_id uuid, p_secret text, p_firmware text, p_protocol text, p_claim_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.till_terminal_claim_offered_v1(uuid, text, text, text, uuid) from public, anon, authenticated;
grant execute on function public.till_terminal_claim_offered_v1(uuid, text, text, text, uuid) to service_role;

-- ── the board reads what it is for ────────────────────────────────────────────────────────────────────────────
-- restates 0984: the answer names the board's purpose, as the owner chose it in the app
create or replace function public.till_terminal_status_v1(p_device_id uuid, p_secret text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_hash text;
  v_row public.till_terminals;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  v_hash := encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex');
  select * into v_row from public.till_terminals
   where device_id = p_device_id and secret_hash = v_hash
   order by (status = 'paired') desc, (status = 'pending_approval') desc, claimed_at desc
   limit 1 for update;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  if v_row.status = 'revoked' then
    return jsonb_build_object('ok', false, 'reason', 'device_revoked');
  end if;
  if not public.feature_effective(v_row.workspace_id, 'counterEmbeddedTerminal') then
    return jsonb_build_object('ok', false, 'reason', 'feature_off');
  end if;
  update public.till_terminals set last_seen_at = now() where id = v_row.id;
  return jsonb_build_object('ok', true, 'status', v_row.status, 'terminal_id', v_row.id,
                            'workspace_id', v_row.workspace_id, 'till_id', v_row.till_id, 'purpose', v_row.purpose);
end;
$fn$;
revoke execute on function public.till_terminal_status_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.till_terminal_status_v1(uuid, text) to service_role;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1128);
