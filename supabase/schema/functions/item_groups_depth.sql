-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_groups_depth()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.parent_id is not null then
    -- the parent is locked: a sub-group made and a parent moved at once do not both pass
    perform 1 from public.item_groups p where p.id = new.parent_id for update;
    if exists (select 1 from public.item_groups p where p.id = new.parent_id and p.parent_id is not null) then
      raise exception 'a sub-group cannot have sub-groups' using errcode = 'DKG11',
        detail = jsonb_build_object('field', 'parent_id', 'reason', 'depth')::text;
    end if;
    if exists (select 1 from public.item_groups c where c.parent_id = new.id) then
      raise exception 'a group with sub-groups cannot become a sub-group' using errcode = 'DKG11',
        detail = jsonb_build_object('field', 'parent_id', 'reason', 'depth')::text;
    end if;
  end if;
  return new;
end;
$function$
