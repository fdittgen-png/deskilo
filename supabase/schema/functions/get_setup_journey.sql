-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.get_setup_journey(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.workspace_setup_journeys;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace reads its setup answers'
      using errcode = '42501';
  end if;
  select * into v from public.workspace_setup_journeys where workspace_id = p_workspace_id;
  if not found then
    return null;
  end if;
  return jsonb_build_object(
    'answers', v.answers,
    'levels', v.levels,
    'version', v.version,
    'updated_at', v.updated_at,
    'updated_by_name', (select public.profile_full_name(p) from public.profiles p where p.id = v.updated_by));
end;
$function$
