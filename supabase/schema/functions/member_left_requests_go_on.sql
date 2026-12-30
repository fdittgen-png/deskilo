-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_left_requests_go_on()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
begin
  -- locked before it is judged: a decision given at this moment is either counted here or finds that the person has left
  for v_event in
    select e.* from public.events e
     where e.workspace_id = new.workspace_id and e.subject_member_id = new.id and e.status = 'pending'
       and e.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
       and e.actor_member_id <> e.subject_member_id
     order by e.id for update
  loop
    if public.request_has_its_yeses(v_event) then
      begin
        update public.events set status = 'confirmed', decided_at = public.business_now(new.workspace_id) where id = v_event.id;
        perform public.event_ledger_entry(v_event);
      exception when sqlstate 'DKB08' then
        -- its day lies in a closed period of the books: that keeps nobody from leaving. It stays as it was, and whoever
        -- recorded it takes it back and records it in the open period
        null;
      end;
    end if;
  end loop;
  return null;
end;
$function$
