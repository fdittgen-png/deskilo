-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profiles_default_workspace_ref()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE'
     and new.default_workspace_id is not distinct from old.default_workspace_id
     and new.default_workspace_network_id is not distinct from old.default_workspace_network_id then
    return new;
  end if;
  if new.default_workspace_id is not null
     and (tg_op = 'INSERT' or new.default_workspace_id is distinct from old.default_workspace_id) then
    select w.network_id into new.default_workspace_network_id
      from public.workspaces w where w.id = new.default_workspace_id;
  elsif tg_op = 'INSERT'
     or new.default_workspace_network_id is distinct from old.default_workspace_network_id then
    new.default_workspace_id := public.local_workspace_of_ref(new.default_workspace_network_id);
  else
    -- The local id was cleared (by its writer or by the workspace's
    -- deletion): the reference it stood for goes with it.
    new.default_workspace_network_id := null;
  end if;
  return new;
end;
$function$
