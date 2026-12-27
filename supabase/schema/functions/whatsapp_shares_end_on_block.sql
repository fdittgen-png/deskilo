-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_shares_end_on_block()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_pair_lock(new.blocker, new.blocked);
  delete from public.account_whatsapp_shares s
   where (s.owner_id = new.blocker and s.shared_with = new.blocked)
      or (s.owner_id = new.blocked and s.shared_with = new.blocker);
  return new;
end;
$function$
