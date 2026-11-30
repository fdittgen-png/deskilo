-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_category_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.service_categories;
  v_text text;
  -- a service moved to another business must hold a category of that one
  v_moved boolean := tg_op = 'UPDATE' and new.workspace_id is distinct from old.workspace_id;
begin
  if tg_op = 'UPDATE' and not v_moved and new.category_id is not distinct from old.category_id and new.category is not distinct from old.category then
    return new;
  end if;
  if new.category_id is not null and (tg_op = 'INSERT' or v_moved or new.category_id is distinct from old.category_id) then
    select * into c from public.service_categories x where x.id = new.category_id and x.workspace_id = new.workspace_id;
    if c.id is null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    if c.retired_at is not null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    new.category := c.label;
  elsif new.category_id is null and tg_op = 'UPDATE' and old.category_id is not null and new.category is not distinct from old.category then
    new.category := null;
  else
    v_text := nullif(btrim(coalesce(new.category, '')), '');
    if new.category is null then
      new.category_id := null;
    elsif v_text is null or char_length(new.category) > 40 then
      -- a blank or too long text stays as it is: services_category_shape refuses it, as before
      return new;
    else
      select * into c from public.service_categories x
       where x.workspace_id = new.workspace_id and lower(btrim(x.label)) = lower(v_text)
       order by (x.retired_at is null) desc, x.sort_order limit 1;
      -- never made here: a label that names no category of the business, or a retired one the service does not hold, is refused
      if c.id is null or (c.retired_at is not null and c.id is distinct from case when tg_op = 'UPDATE' then old.category_id end) then
        raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
      end if;
      new.category_id := c.id;
      new.category := c.label;
    end if;
  end if;
  return new;
end;
$function$
