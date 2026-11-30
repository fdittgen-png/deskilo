-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_home_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (tg_op = 'INSERT' and new.home_location_id is not null)
     or (tg_op = 'UPDATE' and new.home_location_id is distinct from old.home_location_id) then
    -- Whoever writes the home place, by this command or straight to the table, may manage the
    -- stock (a call with no signed-in person is the system's own: a migration, an import).
    if auth.uid() is not null and not public.has_permission(new.workspace_id, 'manageStock') then
      raise exception 'not allowed to configure the stock' using errcode = 'DKN01';
    end if;
    -- The place is read under a share lock: a concurrent deactivation of it (an update of its
    -- row) waits for this write, and a write that comes after sees it deactivated.
    if new.home_location_id is not null then
      perform 1 from public.stock_locations l
        join public.stock_location_kinds k on k.key = l.kind
       where l.id = new.home_location_id and l.workspace_id = new.workspace_id
         and l.active and not k.virtual and l.kind <> 'in_transit'
         for share of l;
      if not found then
        raise exception 'not a place an item can be kept at' using errcode = 'DKG11',
          detail = jsonb_build_object('field', 'home_location_id', 'reason', 'home_invalid')::text;
      end if;
    end if;
  end if;
  return new;
end
$function$
