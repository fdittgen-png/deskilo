-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_records_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.client_records;
begin
  perform pg_advisory_xact_lock_shared(hashtextextended('client_record_holds:' || p_workspace_id::text, 0));
  -- a record being created for this client is written before this, and goes too, or waits and finds that they have left
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  for v_r in select * from public.client_records r
              where r.workspace_id = p_workspace_id and r.member_id = p_member order by r.id for update loop
    if public.client_record_held(p_workspace_id, v_r.id) then
      perform set_config('deskilo.record_disposal', v_r.id::text, true);
      update public.client_records set erase_asked_at = coalesce(erase_asked_at, now()), revision = v_r.revision + 1 where id = v_r.id;
      perform set_config('deskilo.record_disposal', '', true);
    else
      perform public.client_record_dispose(v_r, 'erase', 'membership_erasure', p_member);
    end if;
  end loop;
  -- the erasure itself, by which a new record for this client is refused: their status alone also says that somebody left
  insert into public.client_record_disposals (workspace_id, member_id, action, cause, disposed_by_member_id)
  values (p_workspace_id, p_member, 'erase', 'membership_erasure', p_member);
end;
$function$
