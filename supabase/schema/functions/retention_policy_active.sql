-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_policy_active(p_workspace_id uuid, p_policy_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.retention_policies p
                  where p.id = p_policy_id and p.workspace_id = p_workspace_id and p.retired_at is null) then
    raise exception 'not an active retention policy of the business' using errcode = 'DKX06', detail = 'policy';
  end if;
end;
$function$
