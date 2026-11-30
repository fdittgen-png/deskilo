-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_my_identity_binding()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caller uuid := auth.uid();
  v_count int;
begin
  if v_caller is null then
    raise exception 'not authenticated';
  end if;
  update public.identity_bindings
     set status = 'revoked', revoked_at = now()
   where local_user_id = v_caller and status = 'active';
  get diagnostics v_count = row_count;
  return public.my_identity_status() || jsonb_build_object('revoked', v_count > 0);
end;
$function$
