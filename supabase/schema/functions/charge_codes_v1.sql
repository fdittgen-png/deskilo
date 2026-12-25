-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charge_codes_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'workspaceSettings') or public.has_permission(p_workspace_id, 'issueInvoices')
             or public.has_permission(p_workspace_id, 'viewFinances'))
     or public.feature_effective(p_workspace_id, 'deliveryCharges') is not true then
    raise exception 'not allowed to read the charge codes' using errcode = 'DKN01';
  end if;
  return coalesce((select jsonb_agg(public.charge_code_json(c) order by not c.active, lower(c.label), lower(c.code))
                     from public.charge_codes c where c.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
