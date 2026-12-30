-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_applied_event(p_workspace_id uuid, p_type text, p_actor uuid, p_subject uuid, p_payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (p_workspace_id, p_type, 'created', p_actor, p_subject, p_payload, 'applied', public.business_now(p_workspace_id)) returning id into v_id;
  return v_id;
end $function$
