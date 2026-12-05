-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two check constraints widened to a fourth value; till_terminal_code_create_v1 restated from its live definition at 1085)
--
-- #4675 -- a fourth till board, the Elecrow CrowPanel Advance 10.1 in (ESP32-P4 with an ESP32-C6, a 1024 x 600 EK79007 and a
-- GT911 touch), names itself `elecrow_p4_101_v1` in its pairing code (firmware/till/main/board.h, BOARD_PROFILE_CODE 3). A
-- code is made for it and it connects as the three other boards do:
--   * till_terminal_codes.board_profile and till_terminals.board_profile accept it;
--   * till_terminal_code_create_v1 accepts it among the boards a code is made for.
-- Nothing stored changes: the three other profiles keep their rows. The readable code keeps a board's profile in two bits;
-- this is its last value, so a fifth board widens the code before it is added here.

alter table public.till_terminal_codes drop constraint till_terminal_codes_board_profile_check;
alter table public.till_terminal_codes add constraint till_terminal_codes_board_profile_check
  check (board_profile in ('lcdwiki_e32r40t_v1', 'ideaspark_st7789_v1', 'lcdwiki_e32r28t_v1', 'elecrow_p4_101_v1'));
alter table public.till_terminals drop constraint till_terminals_board_profile_check;
alter table public.till_terminals add constraint till_terminals_board_profile_check
  check (board_profile in ('lcdwiki_e32r40t_v1', 'ideaspark_st7789_v1', 'lcdwiki_e32r28t_v1', 'elecrow_p4_101_v1'));

-- restates 1061 (till_terminal_code_create_v1, its live definition at 1085): the fourth board among those a code is made for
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
     or p_board_profile not in ('lcdwiki_e32r40t_v1', 'ideaspark_st7789_v1', 'lcdwiki_e32r28t_v1', 'elecrow_p4_101_v1')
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

select public.set_deskilo_schema_version(1086);
