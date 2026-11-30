-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.jurisdiction_removal_facts_v1(p_workspace_id uuid, p_provider text DEFAULT NULL::text, p_format text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.accounting_connector_member(p_workspace_id, 'manageBilling');
  return public.jurisdiction_removal_facts_of(p_workspace_id, p_provider, p_format);
end;
$function$
