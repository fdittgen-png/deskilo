-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_choice_set_v1(p_workspace_id uuid, p_kind text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
begin
  insert into public.session_notice_choices (workspace_id, member_id, kind, enabled)
  values (p_workspace_id, v_member, p_kind, p_enabled)
  on conflict (workspace_id, member_id, kind) do update set enabled = excluded.enabled;
  return public.session_notice_choices_v1(p_workspace_id);
end;
$function$
