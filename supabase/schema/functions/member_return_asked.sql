-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_return_asked(p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- a request from before the person left is over: one return, one decision
  update public.events e set status = 'withdrawn', decided_at = public.business_now(e.workspace_id)
    from public.members m
   where m.id = p_member and m.status = 'exited' and e.workspace_id = m.workspace_id
     and e.subject_member_id = m.id and e.type = 'member_join' and e.status = 'pending';
  -- the guard lets this row, and only this row, out of 'exited'
  perform set_config('deskilo.member_return', p_member::text, true);
  update public.members set status = 'pending' where id = p_member and status = 'exited';
  perform set_config('deskilo.member_return', '', true);
end;
$function$
