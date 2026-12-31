-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rest_lets_migration()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- not a right of a person: rights_used stays as it is
  perform set_config('deskilo.rest_lets',
                     array_to_string(array(select r.workspace_id from public.businesses_at_rest r order by r.workspace_id), ','), true);
end
$function$
