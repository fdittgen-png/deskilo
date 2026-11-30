-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_approve_v1(p_terminal_id uuid, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.till_terminals;
  v_member uuid;
begin
  select * into v_row from public.till_terminals where id = p_terminal_id for update;
  if v_row.id is null then
    raise exception 'only the owner connects, approves or removes a till board' using errcode = 'DKN01';
  end if;
  v_member := public.till_terminal_owner(v_row.workspace_id);
  if v_row.status <> 'pending_approval' then
    raise exception 'this board is not waiting for approval' using errcode = 'DKL02', detail = '{"reason": "used"}';
  end if;
  if upper(btrim(coalesce(p_fingerprint, ''))) <> v_row.fingerprint then
    raise exception 'the fingerprint is not this board''s' using errcode = 'DKL02', detail = '{"reason": "fingerprint"}';
  end if;
  update public.till_terminals
     set status = 'revoked', revoked_at = now(), revoked_by = v_member
   where workspace_id = v_row.workspace_id and device_id = v_row.device_id and status = 'paired';
  update public.till_terminals
     set status = 'paired', approved_at = now(), approved_by = v_member
   where id = p_terminal_id
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'status', v_row.status, 'approved_at', v_row.approved_at);
end;
$function$
