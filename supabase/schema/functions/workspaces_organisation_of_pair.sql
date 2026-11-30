-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_organisation_of_pair()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_org uuid;
begin
  if new.pair_id is null then return new; end if;
  v_org := coalesce(new.organisation_id,
    (select w.organisation_id from public.workspaces w
      where w.pair_id = new.pair_id and w.id <> new.id and w.organisation_id is not null
      order by w.id limit 1));
  if v_org is not null then
    perform public.organisation_place(new.id, v_org);
  end if;
  return new;
end;
$function$
