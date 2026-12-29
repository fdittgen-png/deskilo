-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.file_business_rests(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  lock table public.businesses_at_rest in access share mode;
  if current_setting('transaction_isolation') not in ('read committed', 'read uncommitted') then
    begin
      perform 1 from public.workspaces w where w.id = p_workspace_id for share;
    exception when serialization_failure then
      return 'older_view';
    end;
  end if;
  return case when exists (select 1 from public.businesses_at_rest r where r.workspace_id = p_workspace_id) then 'at_rest' else 'awake' end;
end
$function$
