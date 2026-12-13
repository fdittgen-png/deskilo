-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.freelance_projects_category_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.service_categories;
begin
  if new.category_id is not null then
    if tg_op = 'UPDATE' and new.category_id is not distinct from old.category_id and new.workspace_id = old.workspace_id then
      return new;
    end if;
    select * into c from public.service_categories x where x.id = new.category_id and x.workspace_id = new.workspace_id;
    if c.id is null or c.retired_at is not null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    new.category := c.label;
    return new;
  end if;
  select * into c from public.service_categories x
   where x.workspace_id = new.workspace_id and x.retired_at is null and btrim(x.label) <> ''
     and lower(btrim(x.label)) = lower(btrim(coalesce(new.category, '')))
   order by x.sort_order limit 1;
  if c.id is not null then
    new.category_id := c.id;
    new.category := c.label;
  end if;
  return new;
end;
$function$
