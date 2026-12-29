-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_change_waits(p_workspace_id uuid, p_actor uuid, p_payload jsonb, p_apart text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_apart text[] := p_apart || array['validation_stage', 'holders'];
  v_id uuid;
begin
  select e.id into v_id from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'matrix_change' and e.status = 'pending'
     and e.actor_member_id = p_actor and e.payload - v_apart = p_payload - v_apart
   limit 1;
  if v_id is null then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'matrix_change', 'submitted', p_actor, p_actor, p_payload, 'pending')
    returning id into v_id;
  end if;
  return v_id;
end
$function$
