-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.privacy_notice_policy_json(p_workspace_id uuid, p_manifest jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', p.id, 'name', p.name, 'period_months', p.period_months, 'basis', p.basis,
                            'retired', p.retired_at is not null)
    from public.retention_policies p
   where p_manifest ? 'retention_policy_id' and p.workspace_id = p_workspace_id
     and p.id::text = p_manifest ->> 'retention_policy_id';
$function$
