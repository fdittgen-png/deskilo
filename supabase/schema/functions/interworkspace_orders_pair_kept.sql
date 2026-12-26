-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_orders_pair_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if (new.workspace_id, new.buyer_workspace_id) is distinct from (old.workspace_id, old.buyer_workspace_id) then
    raise exception 'a linked order keeps its two businesses' using errcode = 'DKQ05';
  end if;
  return new;
end;
$function$
