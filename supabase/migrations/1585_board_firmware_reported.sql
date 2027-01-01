-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the board's status function takes one defaulted parameter more; it is the service role's only, and the function that
--  calls it for a board of today names none)
--
-- A connected board says which firmware it runs when it asks where it stands, and the server keeps it: until now the
-- version was the one of the day the board was connected, whatever was written on it since. A board of an older firmware
-- names none and keeps the version the server has.

-- the function takes one defaulted parameter more: its old signature goes first, or a call is ambiguous
drop function if exists public.till_terminal_status_v1(uuid, text);
-- restates 1128: 4 of 29 lines change
create or replace function public.till_terminal_status_v1(p_device_id uuid, p_secret text, p_firmware text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_hash text;
  v_row public.till_terminals;
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$'
     or (p_firmware is not null and p_firmware !~ '^[!-~]{1,40}$') then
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
  update public.till_terminals set last_seen_at = now(), firmware = coalesce(p_firmware, firmware) where id = v_row.id;
  return jsonb_build_object('ok', true, 'status', v_row.status, 'terminal_id', v_row.id,
                            'workspace_id', v_row.workspace_id, 'till_id', v_row.till_id, 'purpose', v_row.purpose);
end;
$fn$;
revoke execute on function public.till_terminal_status_v1(uuid, text, text) from public, anon, authenticated;
grant execute on function public.till_terminal_status_v1(uuid, text, text) to service_role;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1585);
