-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_remarked_v1(p_workspace uuid, p_batch uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  b public.take_on_batches := public.take_on_batch_read(p_workspace, p_batch);
begin
  return (select count(*) from public.take_on_marked_lines(b.id));
end;
$function$
