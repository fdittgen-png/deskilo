-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_payment_declaration(p_event uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
  v_actor public.members;
begin
  -- The right first, without a lock: nobody waits on, or holds, a row they
  -- have no right to. Its business and member never change.
  select * into v_event from public.events where id = p_event and type = 'payment';
  select * into v_actor from public.members
   where workspace_id = v_event.workspace_id and user_id = auth.uid() and status = 'active';
  if v_event.id is null or v_actor.id is null
     or v_actor.id not in (v_event.subject_member_id, v_event.actor_member_id) then
    raise exception 'not one of your payments' using errcode = 'DKC08';
  end if;
  -- Then the lock, as the decision takes it, and the event read again under
  -- it: whichever comes second meets a decided event.
  select * into v_event from public.events where id = p_event for update;
  if v_event.status <> 'pending' then
    raise exception 'this declaration was already decided' using errcode = 'DKC13';
  end if;
  update public.events
     set status = 'withdrawn',
         decided_at = public.business_now(v_event.workspace_id),
         payload = payload || jsonb_build_object('withdrawn_by', v_actor.id)
   where id = p_event;
end;
$function$
