-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_client_revoked_invalidate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'active' and new.status = 'revoked' then
    perform public.mcp_invalidate_consent(null, new.client_id, null, 'client_revoked', 'operator');
  end if;
  return new;
end;
$function$
