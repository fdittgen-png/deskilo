-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tell_pause_called_off(p_change_id uuid, p_actor uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.member_term_changes;
begin
  select p.* into v_c from public.member_term_changes c
    join public.member_term_changes p on p.id = c.id or p.group_id = c.group_id
   where c.id = p_change_id and p.kind = 'status' and p.to_status = 'paused';
  if v_c.event_id is null or v_c.state not in ('cancelled', 'refused') then return; end if;
  if exists (select 1 from public.members m where m.id = v_c.member_id and m.status in ('exited', 'tombstone')) then return; end if;
  -- a request that still waits is taken back with the pause: nobody decides on it any more, and it is the entry the member reads
  update public.events e
     set status = 'withdrawn', decided_at = public.business_now(e.workspace_id),
         payload = e.payload || jsonb_build_object('called_off', true, 'withdrawn_by', p_actor, 'effective_on', v_c.due_on)
   where e.id = v_c.event_id and e.status = 'pending';
  if found then return; end if;
  if exists (select 1 from public.events e
              where e.subject_member_id = v_c.member_id and e.type = 'member_status_change'
                and e.payload ->> 'change_id' = v_c.id::text and e.payload ? 'called_off') then return; end if;
  perform public.record_applied_event(v_c.workspace_id, 'member_status_change',
    -- whoever calls it off, else whoever planned it; the member, when that person is gone
    coalesce(p_actor, v_c.requested_by, v_c.member_id), v_c.member_id,
    jsonb_build_object('member_id', v_c.member_id, 'change_id', v_c.id, 'called_off', true, 'effective_on', v_c.due_on));
end;
$function$
