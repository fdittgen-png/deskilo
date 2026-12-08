-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_mirror_guest_passes()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    perform public.use_catalogue_drop_holdings(old.workspace_id, 'guest_passes', array[old.id::text]);
    return old;
  end if;
  perform public.use_catalogue_put_guest_pass(new);
  return new;
end
$function$
