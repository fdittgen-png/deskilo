-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_pair_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if current_user in ('authenticated', 'anon')
     and (new.pair_id is distinct from old.pair_id
       or new.environment is distinct from old.environment
       or new.created_by is distinct from old.created_by
       or new.organisation_id is distinct from old.organisation_id) then
    raise exception 'the pair, environment, creator and organisation of a workspace are set by the server'
      using errcode = '42501';
  end if;
  return new;
end;
$function$
