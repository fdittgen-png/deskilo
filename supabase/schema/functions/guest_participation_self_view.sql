-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.guest_participation_self_view(p guest_participations)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', p.id,
    'workspace_id', p.workspace_id,
    'workspace_name', (select w.name from public.workspaces w where w.id = p.workspace_id),
    'site_id', p.site_id,
    'site_name', (select s.name from public.sites s where s.id = p.site_id),
    'status', case when p.status in ('requested', 'confirmed') and p.ends_at < public.business_now(p.workspace_id)
                   then 'expired' else p.status end,
    'starts_at', p.starts_at,
    'ends_at', p.ends_at,
    'message', p.message,
    'requested_at', p.requested_at,
    'decided_at', p.decided_at,
    'cancelled_at', p.cancelled_at,
    'revision', p.revision);
$function$
