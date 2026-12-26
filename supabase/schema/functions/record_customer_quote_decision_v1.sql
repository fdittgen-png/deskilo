-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_customer_quote_decision_v1(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_decision text, p_decided_on date, p_source text, p_evidence text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  return public.customer_quote_decide(p_workspace_id, p_quote_id, p_revision, p_decision, p_decided_on, p_source, p_evidence, v_actor.id);
end
$function$
