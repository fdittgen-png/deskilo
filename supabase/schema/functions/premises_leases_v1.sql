-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.premises_leases_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  perform public.lease_actor(p_workspace_id, false);
  return jsonb_build_object('leases', coalesce((
    select jsonb_agg(public.premises_lease_json(l) order by l.starts_on desc, l.id)
      from public.premises_leases l where l.workspace_id = p_workspace_id), '[]'::jsonb));
end;
$function$
