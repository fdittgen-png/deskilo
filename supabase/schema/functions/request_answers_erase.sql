-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_answers_erase(p_workspace_id uuid, p_operations text[], p_subject uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.purchase_requests
   where workspace_id = p_workspace_id and operation = any (p_operations) and result ->> 'subject_id' = p_subject::text;
end;
$function$
