-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_holds_json(p_hold retention_holds)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', p_hold.id, 'workspace_id', p_hold.workspace_id,
    'issuer_site_id', p_hold.issuer_site_id, 'class', p_hold.doc_class, 'reason', p_hold.reason,
    'placed_at', p_hold.placed_at, 'released_at', p_hold.released_at,
    'release_reason', p_hold.release_reason, 'retention_policy_id', p_hold.retention_policy_id);
$function$
