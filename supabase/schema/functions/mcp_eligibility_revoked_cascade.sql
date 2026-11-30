-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_eligibility_revoked_cascade()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'active' and new.status <> 'active' then
    update public.mcp_action_confirmations set status = 'revoked'
     where eligibility_grant_id = new.id and status in ('pending', 'acknowledged');
  end if;
  return new;
end;
$function$
