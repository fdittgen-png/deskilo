-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_terms_by_command()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if current_user in ('authenticated', 'anon')
     and (new.subscription_pct is distinct from old.subscription_pct or new.status is distinct from old.status) then
    raise exception 'a share or a status changes through its command' using errcode = '42501';
  end if;
  return new;
end;
$function$
