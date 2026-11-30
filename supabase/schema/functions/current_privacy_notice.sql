-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.current_privacy_notice(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'installation', (select jsonb_build_object('id', n.id, 'version', n.version,
                       'published_at', n.published_at, 'manifest', n.manifest)
                       from public.privacy_notices n
                      where n.space_id is null and n.status = 'published'),
    'workspace', case when p_workspace_id is not null and public.is_member_of(p_workspace_id) then
                   (select jsonb_build_object('id', n.id, 'version', n.version,
                       'published_at', n.published_at, 'manifest', n.manifest,
                       'retention_policy', public.privacy_notice_policy_json(n.space_id, n.manifest))
                      from public.privacy_notices n
                     where n.space_id = p_workspace_id and n.status = 'published')
                 end,
    'acknowledged', (select coalesce(jsonb_agg(jsonb_build_object(
                        'version', n.version, 'workspace_id', n.space_id,
                        'acknowledged_at', a.acknowledged_at, 'legacy', a.legacy)
                        order by a.acknowledged_at), '[]'::jsonb)
                       from public.privacy_notice_acknowledgments a
                       join public.privacy_notices n on n.id = a.notice_id
                      where a.user_id = auth.uid()))
   where auth.uid() is not null;
$function$
