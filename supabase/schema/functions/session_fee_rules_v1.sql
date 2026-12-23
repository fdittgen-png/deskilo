-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_rules_v1(p_workspace_id uuid, p_practitioner_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.session_fee_actor(p_workspace_id);
  return coalesce((
    select jsonb_agg(public.session_fee_rule_json(r) order by e.practitioner_id, r.engagement_id, r.service_id nulls first, r.valid_from)
      from public.session_fee_rules r join public.session_practitioner_engagements e on e.id = r.engagement_id
     where r.workspace_id = p_workspace_id and (p_practitioner_id is null or e.practitioner_id = p_practitioner_id)), '[]'::jsonb);
end;
$function$
