-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_task_ends_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', new.state, 'ended_at', now())
   where e.type = 'stock_count_overdue' and e.payload ->> 'task' = new.id::text and not (e.payload ? 'ended');
  return new;
end;
$function$
