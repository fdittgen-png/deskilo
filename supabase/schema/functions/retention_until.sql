-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_until(p_workspace_id uuid, p_class text, p_document_date date)
 RETURNS date
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members := public.my_active_member(p_workspace_id);
begin
  if p_document_date is null then return null; end if;
  return (public.retention_assess(p_workspace_id, null, array[p_class], p_document_date) ->> 'retain_until')::date;
end;
$function$
