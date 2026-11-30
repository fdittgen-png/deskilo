-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_active_binding()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_binding uuid;
begin
  select b.id into v_binding
    from public.identity_bindings b
    join auth.users u on u.id = b.local_user_id
   where b.local_user_id = auth.uid() and b.status = 'active'
     and b.installation_id = public.installation_id()
     and u.deleted_at is null and not coalesce(u.is_anonymous, false)
     and not coalesce(u.banned_until > now(), false);
  return v_binding;
end;
$function$
