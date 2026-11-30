-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clear_house_prices_pending(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.is_owner_of(p_workspace_id), false) then
    raise exception 'only an owner of this business may do this' using errcode = '42501';
  end if;
  update public.organisation_houses set prices_pending = false
   where workspace_id = p_workspace_id and prices_pending;
end;
$function$
