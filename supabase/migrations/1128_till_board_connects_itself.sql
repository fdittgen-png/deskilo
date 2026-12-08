-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a nullable column; till_terminal_code_create_v1 restated with one defaulted parameter; a new function for the
--  board, the service role's only; till_terminal_status_v1 restated with the board's purpose; an app or a board of
--  today never names the new parameter, never asks the new function and reads no new key)
--
-- #4734 -- a board without a touchscreen connects itself. The owner scans its QR code in Settings > Devices and presses
-- Connect, which gives a code bound to the board's id and to the sha256 of its secret, both read from the QR (0984). A
-- board with a keypad types that code (till_terminal_claim_v1); a board without one cannot, so while it shows its QR it
-- asks, with its secret, whether a code was given for it:
--   * The QR of such a board carries a value the board draws at random each time it shows its QR (`n`). The app passes
--     it to till_terminal_code_create_v1, which keeps its sha256 with the code; a code made without it is only typed.
--   * till_terminal_claim_offered_v1 takes the board's secret and its current value. It claims the code given for that
--     board, bound to the hash of that secret and made from the QR the board shows now, exactly as a typed code is
--     claimed (the same checks: the feature, an active till, a payment kept for another till). The QR names the hash,
--     never the secret; and a photograph of an older QR names a value the board no longer has.
--   * A board that is connected (pending approval or paired) is told where it stands and claims nothing new: moving it
--     to another business is the owner's Remove first. Codes open for the board in more than one business claim
--     nothing. Anything else answers `none`, whatever the cause, so the answer says nothing about codes, and a request
--     that proves nothing changes nothing.
--   * till_terminal_status_v1 now names the board's purpose (a till, a price tag or a seat display), which the owner
--     chooses in the app: a board without a keypad shows what it is chosen for.
-- How often a board may ask is bounded where it asks (the embedded-till function, per source and per board).

alter table public.till_terminal_codes
  add column offer_nonce_hash text check (offer_nonce_hash ~ '^[0-9a-f]{64}$');
-- audience: all row readers (no client role reads the codes; the board's functions are the service role's)

-- ── the code names the QR it was made from ────────────────────────────────────────────────────────────────────
-- the code's function takes one defaulted parameter more: its old signature goes first, or a call is ambiguous
drop function if exists public.till_terminal_code_create_v1(uuid, uuid, uuid, text, text);
-- restates 1086: a QR's value (p_offer_nonce, 32 hex), when it names one, is kept as its sha256 with the code
create or replace function public.till_terminal_code_create_v1(
  p_workspace_id uuid, p_till_id uuid, p_device_id uuid, p_board_profile text, p_secret_hash text,
  p_offer_nonce text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_code text;
  v_minutes int;
  v_attempts int;
  v_row public.till_terminal_codes;
  v_me uuid := public.till_terminal_owner(p_workspace_id);
begin
  if not exists (select 1 from public.counter_tills t
                  where t.workspace_id = p_workspace_id and t.id = p_till_id and t.active) then
    raise exception 'not an active till of this business' using errcode = 'DKL02', detail = '{"reason": "till"}';
  end if;
  if p_device_id is null or p_board_profile is null
     or p_board_profile not in ('lcdwiki_e32r40t_v1', 'ideaspark_st7789_v1', 'lcdwiki_e32r28t_v1', 'elecrow_p4_101_v1')
     or coalesce(p_secret_hash, '') !~ '^[0-9a-f]{64}$'
     or (p_offer_nonce is not null and p_offer_nonce !~ '^[0-9a-f]{32}$') then
    raise exception 'not a till board''s QR code' using errcode = 'DKL02', detail = '{"reason": "board"}';
  end if;
  if exists (select 1 from public.till_terminals d
              where d.device_id = p_device_id and d.secret_hash = p_secret_hash and d.status <> 'revoked'
                and d.pending_payment is not null and (d.workspace_id <> p_workspace_id or d.till_id <> p_till_id)) then
    raise exception 'this board keeps a payment not settled' using errcode = 'DKL02', detail = '{"reason": "pending_payment"}';
  end if;
  v_minutes := least(15, greatest(1, coalesce((public.setting_value(p_workspace_id, 'counter.terminal_pair_minutes') #>> '{}')::int, 5)));
  v_attempts := least(10, greatest(1, coalesce((public.setting_value(p_workspace_id, 'counter.terminal_pair_attempts') #>> '{}')::int, 5)));
  update public.till_terminal_codes c
     set cancelled_at = now()
   where c.workspace_id = p_workspace_id and c.device_id = p_device_id
     and c.claimed_at is null and c.cancelled_at is null and c.expires_at > now();
  v_code := public.till_terminal_new_code();
  insert into public.till_terminal_codes
    (workspace_id, till_id, code_hash, device_id, board_profile, secret_hash, fingerprint, created_by, expires_at,
     attempts_left, offer_nonce_hash)
  values (p_workspace_id, p_till_id, encode(extensions.digest(v_code, 'sha256'), 'hex'), p_device_id,
          p_board_profile, p_secret_hash, public.till_terminal_fingerprint(p_secret_hash),
          v_me,
          now() + make_interval(mins => v_minutes), v_attempts,
          case when p_offer_nonce is not null
               then encode(extensions.digest(decode(p_offer_nonce, 'hex'), 'sha256'), 'hex') end)
  returning * into v_row;
  return jsonb_build_object(
    'code_id', v_row.id,
    'code', substr(v_code, 1, 4) || '-' || substr(v_code, 5, 4) || '-' || substr(v_code, 9, 4),
    'expires_at', v_row.expires_at);
end;
$fn$;
revoke execute on function public.till_terminal_code_create_v1(uuid, uuid, uuid, text, text, text) from public, anon;
grant execute on function public.till_terminal_code_create_v1(uuid, uuid, uuid, text, text, text) to authenticated;

-- ── the board claims the code given for it ────────────────────────────────────────────────────────────────────
create or replace function public.till_terminal_claim_offered_v1(
  p_device_id uuid, p_secret text, p_offer_nonce text, p_firmware text, p_protocol text, p_claim_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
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
$fn$;
revoke execute on function public.till_terminal_claim_offered_v1(uuid, text, text, text, text, uuid) from public, anon, authenticated;
grant execute on function public.till_terminal_claim_offered_v1(uuid, text, text, text, text, uuid) to service_role;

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
