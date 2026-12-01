-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_personal_data_admin_role(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  select r.id into v_id from public.workspace_roles r
   where r.workspace_id = p_workspace_id and r.key = 'personal_data_admin';
  if v_id is not null then return v_id; end if;
  insert into public.workspace_roles
    (workspace_id, key, permissions, names, sort_order, active, builtin)
  values (p_workspace_id, 'personal_data_admin', array['managePrivacy']::text[],
          public.personal_data_admin_role_names(), 90, true, false)
  returning id into v_id;
  return v_id;
end $function$
