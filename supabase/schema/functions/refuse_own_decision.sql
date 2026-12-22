-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_own_decision(p_workspace_id uuid, p_permission text, p_member_id uuid, p_message text, p_also text DEFAULT NULL::text, p_limit_counts boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.refuse('DKX11',
    jsonb_build_object('problem', 'self')
      || case when public.mcp_is_delegated() then '{"who": [], "more": 0}'::jsonb
              else public.decision_waits_for(p_workspace_id, p_permission, p_member_id, p_also) end
      || case when p_limit_counts then jsonb_build_object('limit', public.purchase_own_limit_units(p_workspace_id))
              else '{}'::jsonb end,
    p_message);
end;
$function$
