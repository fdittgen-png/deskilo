-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_recorded_event(p_event_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
begin
  select e.* into v_event from public.events e where e.id = p_event_id and e.status = 'pending' for update;
  if v_event.id is null or public.mcp_is_delegated() or not public.recorded_event_settles(v_event) then
    return false;
  end if;
  insert into public.event_decisions (event_id, member_id, decision) values (v_event.id, v_event.actor_member_id, 'accept');
  update public.events set status = 'confirmed', decided_at = public.business_now(v_event.workspace_id) where id = p_event_id;
  perform public.event_ledger_entry(v_event);
  if exists (select 1 from public.effective_validation_policy(v_event.workspace_id, v_event.type)) then
    perform public.record_sole_decision(v_event.workspace_id, v_event.actor_member_id, 'request_accepted',
      (v_event.payload ->> 'amount_cents')::bigint, null, null, v_event.id);
  end if;
  return true;
end;
$function$
