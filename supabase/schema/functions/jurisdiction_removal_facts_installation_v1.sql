-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.jurisdiction_removal_facts_installation_v1(p_provider text DEFAULT NULL::text, p_format text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_checked bigint;
  v_spaces jsonb;
begin
  select count(*) into v_checked from public.workspaces;
  select coalesce(jsonb_agg(f order by f ->> 'workspace_id'), '[]'::jsonb) into v_spaces
    from (
      select public.jurisdiction_removal_facts_of(w.id, p_provider, p_format) as f
        from public.workspaces w
    ) x
   where f -> 'enabled_capabilities' <> '[]'::jsonb
      or f -> 'unsettled_transmissions' <> '[]'::jsonb
      or f -> 'needed_correction_routes' <> '[]'::jsonb;
  return jsonb_build_object(
    'scope', 'installation',
    'provider', nullif(btrim(coalesce(p_provider, '')), ''),
    'format', nullif(btrim(coalesce(p_format, '')), ''),
    'workspaces_checked', v_checked,
    'workspaces', v_spaces);
end;
$function$
