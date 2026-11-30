-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_open_session(p_workspace_id uuid, p_till text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_till uuid;
  v_session uuid;
begin
  begin v_till := nullif(p_till, '')::uuid; exception when others then v_till := null; end;
  -- share-locked: a close (for update) waits for the transaction that took the session, as for a sale
  select s.id into v_session from public.counter_till_sessions s
   where s.workspace_id = p_workspace_id and s.till_id = v_till and s.state = 'open' for share;
  if v_session is null then
    raise exception 'open the till first' using errcode = 'DKL12',
      detail = jsonb_build_object('reason', 'till_open_first', 'till_id', v_till)::text;
  end if;
  return v_session;
end;
$function$
