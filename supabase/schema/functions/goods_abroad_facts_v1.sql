-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_facts_v1(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.issuing_member(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  return public.goods_abroad_facts(p_workspace_id, p_subject);
end
$function$
