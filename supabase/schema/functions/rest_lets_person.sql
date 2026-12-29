-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rest_lets_person(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.businesses_at_rest set rights_used = rights_used + 1, right_last_at = now() where workspace_id = p_workspace_id;
  -- both rooms: a member of the live room stands in the test room too
  if found then
    perform set_config('deskilo.rest_lets', array_to_string(public.business_rest_rooms(p_workspace_id), ','), true);
  end if;
end
$function$
