-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_keep_whole_day_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- a value somebody writes is never taken over: a new business has the rule from its beginning, another keeps its day
  new.whole_day_counts_two_from := case when tg_op = 'UPDATE' then old.whole_day_counts_two_from else date '2000-01-01' end;
  return new;
end;
$function$
