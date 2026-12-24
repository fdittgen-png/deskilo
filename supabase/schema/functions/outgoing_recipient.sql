-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.outgoing_recipient(p_workspace_id uuid, p_recipient text, OUT address text, OUT replaced boolean)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  address := p_recipient;
  replaced := false;
  -- without an address on file there is nothing to replace: practice is refused where the live side would be
  if p_recipient is null or not public.is_test_side(p_workspace_id) then
    return;
  end if;
  replaced := true;
  address := (select nullif(btrim(u.email), '') from auth.users u
               where u.id = auth.uid()
                 and u.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                 and u.email !~ '[\r\n]');
end;
$function$
