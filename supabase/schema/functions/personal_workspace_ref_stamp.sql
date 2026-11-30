-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.personal_workspace_ref_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.workspace_id is not null then
    select w.network_id into new.workspace_network_id
      from public.workspaces w where w.id = new.workspace_id;
  else
    new.workspace_id := public.local_workspace_of_ref(new.workspace_network_id);
  end if;
  return new;
end;
$function$
