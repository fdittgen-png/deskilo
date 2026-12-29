-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_copied(p_business uuid, p_place uuid, p_release_print text, p_copy_print text, p_rows bigint, p_files bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.business_departures set copy_print = p_copy_print, copy_rows = p_rows, copy_files = p_files, copied_at = now()
   where business_id = p_business and place_id = p_place and ended_at is null and released_at is null and copy_print is null
     and public.business_move_print(release) = p_release_print;
  if not found then
    return public.business_move_no('newer_copy', 'a newer copy was begun, or the business was woken: this copy can never start');
  end if;
  return '{"copied": true}';
end
$function$
