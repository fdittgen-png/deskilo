-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_place_check(p_workspace_id uuid, p_kind text, p_place_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_place_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
end $function$
