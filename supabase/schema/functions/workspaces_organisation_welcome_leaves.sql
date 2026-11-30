-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_organisation_welcome_leaves()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.organisation_id is not null and new.organisation_id is distinct from old.organisation_id then
    update public.organisations o set welcoming_houses = array_remove(o.welcoming_houses, old.id)
     where o.id = old.organisation_id and old.id = any (o.welcoming_houses);
  end if;
  return new;
end;
$function$
