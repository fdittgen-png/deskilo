-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_step_acknowledge(p_workspace_id uuid, p_step text)
 RETURNS readiness_acknowledgements
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_step jsonb := public.setup_step_markable(p_workspace_id, p_step);
  v public.readiness_acknowledgements;
begin
  insert into public.readiness_acknowledgements (workspace_id, user_id, section, material_revision)
  values (p_workspace_id, auth.uid(), p_step, md5(p_step || ':' || coalesce(v_step->>'state', '')))
  on conflict on constraint readiness_acknowledgements_key do update
    set material_revision = excluded.material_revision, acknowledged_at = now()
  returning * into v;
  return v;
end;
$function$
