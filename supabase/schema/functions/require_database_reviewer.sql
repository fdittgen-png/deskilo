-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_database_reviewer(p_provision boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_binding uuid := public.my_active_binding();
  v_admin public.database_administrators;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if v_binding is null then raise exception 'no verified identity binding'; end if;
  select * into v_admin from public.database_administrators
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and binding_id = v_binding and status = 'active';
  if v_admin.id is null then raise exception 'not a database administrator here'; end if;
  if coalesce(auth.jwt()->>'aal', 'aal1') <> 'aal2' then
    raise exception 'a database decision needs a second factor (aal2)';
  end if;
  if p_provision and not v_admin.can_provision then
    raise exception 'provisioning administrators is a separate authority';
  end if;
  return v_admin.id;
end;
$function$
