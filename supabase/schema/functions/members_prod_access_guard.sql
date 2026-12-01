-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_prod_access_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_role text;
begin
  select * into v_ws from public.workspaces where id = new.workspace_id;
  if v_ws.environment <> 'prod' or v_ws.pair_id is null or new.is_owner or new.user_id is null
     or new.status <> 'active' then
    return new;
  end if;
  v_role := case when new.co_owner = 'active' then 'co_owner'
                 when new.is_admin then 'admin' else 'member' end;
  if not public.role_holds(new.workspace_id, v_role, 'accessProd') then
    raise exception 'this role has no access to the production workspace';
  end if;
  return new;
end;
$function$
