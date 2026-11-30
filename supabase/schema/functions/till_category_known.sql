-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_category_known()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.till_category is not null
     and new.till_category is distinct from (case when tg_op = 'UPDATE' then old.till_category end)
     and not exists (select 1 from public.till_categories c
                      where c.workspace_id = new.workspace_id and c.code = new.till_category and not c.archived) then
    perform public.refuse('DKG04', '{"reason": "till_category"}'::jsonb, 'not a till category of this business');
  end if;
  return new;
end;
$function$
