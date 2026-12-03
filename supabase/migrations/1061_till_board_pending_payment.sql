-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns on till_terminals; one new function; till_terminals_v1, till_terminal_code_create_v1 and
-- till_terminal_claim_v1 restated from their live definitions at 1059; nothing stored changes)
-- audience: all row readers (till_terminals has no grant to any client role: only its definer functions read it)
--
-- #4455 terminal_pending_record_guard -- a till board keeps a payment it could not prove until it is settled, and only the
-- board knows it. The board now says so:
--   * till_terminal_pending_report_v1: the board, proving its secret, reports the payment it keeps (its request, receipt,
--     amount and currency) or that it keeps none. The server keeps it on the board's row, with since when.
--   * till_terminals_v1 shows it, so the owner's Remove names it and asks again: a lost or broken board stays removable.
--   * till_terminal_code_create_v1 refuses a code that would connect the board to another till, of this business or
--     another, while it keeps one, and till_terminal_claim_v1 refuses such a code given before the board reported it:
--     the payment is settled under the till and business it was made in.
--     The board is the same board by its id AND its secret's sha256: another device naming the same id blocks nothing.

alter table public.till_terminals
  add column pending_payment jsonb,
  add column pending_since timestamptz,
  add constraint till_terminals_pending_since check ((pending_payment is null) = (pending_since is null));

comment on column public.till_terminals.pending_payment is
  '#4455 -- the payment the board keeps and has not settled, as it reported it: {request_id, receipt_id, amount_minor, currency}';

-- The board reports the payment it keeps, or null for none. Its proof is its secret, as for till_terminal_status_v1; the
-- row is the board's current one. A report of the same request keeps its since.
create or replace function public.till_terminal_pending_report_v1(p_device_id uuid, p_secret text, p_pending jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_hash text;
  v_row public.till_terminals;
  v_pending jsonb;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  v_hash := encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex');
  select * into v_row from public.till_terminals
   where device_id = p_device_id and secret_hash = v_hash and status <> 'revoked'
   order by (status = 'paired') desc, claimed_at desc
   limit 1 for update;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'pair_proof_invalid');
  end if;
  if p_pending is not null and jsonb_typeof(p_pending) <> 'null' then
    if jsonb_typeof(p_pending) <> 'object'
       or coalesce(p_pending ->> 'request_id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or coalesce(p_pending ->> 'receipt_id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or coalesce(p_pending ->> 'amount_minor', '') !~ '^(0|-?[1-9][0-9]{0,17})$'
       or coalesce(p_pending ->> 'currency', '') !~ '^[A-Z]{3}$' then
      return jsonb_build_object('ok', false, 'reason', 'protocol_unsupported');
    end if;
    v_pending := jsonb_build_object('request_id', p_pending ->> 'request_id', 'receipt_id', p_pending ->> 'receipt_id',
                                    'amount_minor', p_pending ->> 'amount_minor', 'currency', p_pending ->> 'currency');
  end if;
  update public.till_terminals
     set pending_payment = v_pending,
         pending_since = case when v_pending is null then null
                              when pending_payment ->> 'request_id' = v_pending ->> 'request_id' then pending_since
                              else now() end,
         last_seen_at = now()
   where id = v_row.id;
  return jsonb_build_object('ok', true);
end;
$fn$;
revoke execute on function public.till_terminal_pending_report_v1(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.till_terminal_pending_report_v1(uuid, text, jsonb) to service_role;

-- restates 1002 (till_terminals_v1, its live definition at 1059): each board says the payment it keeps, with since when
CREATE OR REPLACE FUNCTION public.till_terminals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'counterEmbeddedTerminal',
    'not allowed to see the till boards', 'till boards are off in this business');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', d.id, 'till_id', d.till_id, 'till_name', t.name, 'device_id', d.device_id,
             'board_profile', d.board_profile, 'fingerprint', d.fingerprint, 'firmware', d.firmware,
             'status', d.status, 'claimed_at', d.claimed_at, 'approved_at', d.approved_at,
             'last_seen_at', d.last_seen_at,
             'cashier_asked', d.status = 'paired' and public.till_terminal_cashier_asked(d.id),
             'lease', public.till_terminal_lease_shown(public.till_terminal_current_lease(d.id)),
             'pending', case when d.pending_payment is null then null
                             else d.pending_payment || jsonb_build_object('since', d.pending_since) end) order by d.claimed_at desc, d.id)
      from public.till_terminals d
      join public.counter_tills t on t.workspace_id = d.workspace_id and t.id = d.till_id
     where d.workspace_id = p_workspace_id and d.status <> 'revoked'), '[]'::jsonb);
end;
$function$;
revoke execute on function public.till_terminals_v1(uuid) from public, anon;
grant execute on function public.till_terminals_v1(uuid) to authenticated;

-- restates 1016 (till_terminal_code_create_v1, its live definition at 1059): a board that keeps a payment is connected to
-- no other till until it is settled
CREATE OR REPLACE FUNCTION public.till_terminal_code_create_v1(p_workspace_id uuid, p_till_id uuid, p_device_id uuid, p_board_profile text, p_secret_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
     or p_board_profile not in ('lcdwiki_e32r40t_v1', 'ideaspark_st7789_v1', 'lcdwiki_e32r28t_v1')
     or coalesce(p_secret_hash, '') !~ '^[0-9a-f]{64}$' then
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
     attempts_left)
  values (p_workspace_id, p_till_id, encode(extensions.digest(v_code, 'sha256'), 'hex'), p_device_id,
          p_board_profile, p_secret_hash, public.till_terminal_fingerprint(p_secret_hash),
          v_me,
          now() + make_interval(mins => v_minutes), v_attempts)
  returning * into v_row;
  return jsonb_build_object(
    'code_id', v_row.id,
    'code', substr(v_code, 1, 4) || '-' || substr(v_code, 5, 4) || '-' || substr(v_code, 9, 4),
    'expires_at', v_row.expires_at);
end;
$function$;
revoke execute on function public.till_terminal_code_create_v1(uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.till_terminal_code_create_v1(uuid, uuid, uuid, text, text) to authenticated;

-- restates 0984 (till_terminal_claim_v1, its live definition at 1059): a code given before the board reported the payment
-- it keeps connects it to no other till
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
$function$;
revoke execute on function public.till_terminal_claim_v1(text, uuid, text, text, text, uuid) from public, anon, authenticated;
grant execute on function public.till_terminal_claim_v1(text, uuid, text, text, text, uuid) to service_role;

select public.set_deskilo_schema_version(1061);
