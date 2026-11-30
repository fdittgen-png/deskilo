-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_or_finance_actor(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.has_permission(p_workspace_id, 'issueInvoices') and public.feature_effective(p_workspace_id, 'counterReceipts') then
    return public.counter_till_actor(p_workspace_id);
  end if;
  return public.counter_finance_actor(p_workspace_id);
end;
$function$
