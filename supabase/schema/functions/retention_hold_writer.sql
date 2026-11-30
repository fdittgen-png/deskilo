-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_hold_writer(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing places or releases a hold' using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'accountingBook') then
    raise exception 'the accounting books are off in this workspace' using errcode = '0A000';
  end if;
end;
$function$
