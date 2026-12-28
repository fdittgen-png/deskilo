-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_groups_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  return (select coalesce(jsonb_agg(public.whatsapp_group_values(g) || jsonb_build_object('id', g.id, 'older_apps', g.older_apps,
            'link_version', g.link_version, 'link_ok', public.whatsapp_link_ok(g.link),
            'reports', (select count(*) from public.workspace_whatsapp_group_marks k join public.members m on m.id = k.member_id and m.status = 'active'
                         where k.group_id = g.id and k.broken_version = g.link_version)) order by g.sort_order, g.name, g.id), '[]'::jsonb)
            from public.workspace_whatsapp_groups g where g.workspace_id = p_workspace_id);
end;
$function$
