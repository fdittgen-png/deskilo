-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_decided_by(p_absence member_absences, p_me uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.events := jsonb_populate_record(null::public.events, jsonb_build_object(
    'workspace_id', p_absence.workspace_id, 'type', 'member_absence', 'subject_member_id', p_absence.member_id,
    'actor_member_id', coalesce(p_absence.asked_by, p_absence.member_id)));
begin
  return exists (select 1 from public.request_deciders(e) d where d.member_id = p_me)
      or public.request_decided_alone(e, p_me)
      -- an owner whose rule lets them decide what they asked themselves
      or (e.actor_member_id = p_me and exists (select 1 from public.members m where m.id = p_me and m.is_owner)
          and coalesce((select vp.owner_may_self_validate
                          from public.effective_validation_policy(p_absence.workspace_id, 'member_absence') vp), false));
end;
$function$
