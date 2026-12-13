-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_payment_session(p_workspace_id uuid, p_session_id uuid)
 RETURNS counter_till_sessions
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sess public.counter_till_sessions;
begin
  if p_session_id is null and not public.feature_effective(p_workspace_id, 'counterTillSessions') then
    return v_sess;
  end if;
  -- share-locked: a close (for update) waits for this transaction, and a session closed first refuses the act
  select * into v_sess from public.counter_till_sessions s
   where s.id = p_session_id and s.workspace_id = p_workspace_id for share;
  if v_sess.id is null or v_sess.state <> 'open' then
    raise exception 'open the till first' using errcode = 'DKL12',
      detail = jsonb_build_object('reason', case when v_sess.id is null then 'till_open_first' else 'closed' end, 'till_id', v_sess.till_id)::text;
  end if;
  return v_sess;
end
$function$
