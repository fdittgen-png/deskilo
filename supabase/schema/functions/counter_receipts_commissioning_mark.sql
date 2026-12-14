-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipts_commissioning_mark()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sess public.counter_till_sessions;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select * into v_sess from public.counter_till_sessions s where s.workspace_id = new.workspace_id and s.id = new.till_session_id;
  new.uncommissioned := (public.counter_commissioning_state(new.workspace_id, v_sess.till_id, v_sess.app_release) ->> 'state') = 'not_commissioned';
  return new;
end;
$function$
