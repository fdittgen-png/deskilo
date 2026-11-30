-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_administrator_role(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  select r.id into v_id from public.workspace_roles r
   where r.workspace_id = p_workspace_id and r.builtin;
  if v_id is not null then return v_id; end if;
  -- The key `admin` is refused to every other door (0247, 0251), so no
  -- custom role can already hold it.
  insert into public.workspace_roles
    (workspace_id, key, permissions, names, sort_order, active, builtin)
  values (p_workspace_id, 'admin', '{}'::text[],
          public.administrator_role_names(), 0, true, true)
  returning id into v_id;
  return v_id;
end $function$
