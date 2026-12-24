-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_link_tells_asker(p_type text, p_subject_kind text, p_link_id uuid, p_workspace_id uuid, p_asked_by uuid, p_state text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_to uuid;
begin
  select m.id into v_to from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and (m.id = p_asked_by or m.is_owner)
   order by (m.id is not distinct from p_asked_by) desc, m.joined_at, m.id limit 1;
  if v_to is null then
    return;
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, p_type, 'created', v_to, v_to,
          jsonb_build_object('answered_link', p_link_id, 'subject_kind', p_subject_kind, 'answer', p_state,
                             'ended', p_state, 'ended_at', now()), 'applied');
end;
$function$
