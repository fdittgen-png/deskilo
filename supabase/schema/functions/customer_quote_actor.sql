-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_quote_actor(p_workspace uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if public.mcp_is_delegated() then
    raise exception 'quotes are made in the app, not by an assistant' using errcode = 'DKQ07';
  end if;
  if public.feature_effective(p_workspace, 'customerQuotes') is not true then
    raise exception 'quotes are not switched on in this business' using errcode = 'DKQ10';
  end if;
  return public.issuing_member(p_workspace);
end
$function$
