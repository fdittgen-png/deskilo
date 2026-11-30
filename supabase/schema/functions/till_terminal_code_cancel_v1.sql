-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_code_cancel_v1(p_code_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.till_terminal_codes;
  v_me uuid;
begin
  select * into v_row from public.till_terminal_codes where id = p_code_id for update;
  if v_row.id is null then
    raise exception 'only the owner connects, approves or removes a till board' using errcode = 'DKN01';
  end if;
  v_me := public.till_terminal_owner(v_row.workspace_id);
  if v_row.claimed_at is not null or v_row.cancelled_at is not null or v_row.expires_at <= now() then
    return false;
  end if;
  update public.till_terminal_codes set cancelled_at = now() where id = p_code_id;
  return true;
end;
$function$
