-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clear_badge_pin()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.account_badge_pins where user_id = auth.uid();
  -- Without a PIN nothing may sign in with a tag: clearing the PIN
  -- disarms every badge at once.
  update public.member_badges b
     set auth_enabled = false
    from public.members m
   where b.member_id = m.id and m.user_id = auth.uid()
     and b.auth_enabled;
end;
$function$
