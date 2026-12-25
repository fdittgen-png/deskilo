-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_values_guard(p_batch uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.take_on_rows where batch_id = p_batch and data is null and record_id is null
                and verdict is distinct from 'refused') then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "values_gone"}'::jsonb,
      'the values of this file are not kept any more: bring the file again');
  end if;
end;
$function$
