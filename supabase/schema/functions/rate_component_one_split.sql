-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rate_component_one_split()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_other text;
begin
  -- an update that only ends a row, or changes nothing of its split, makes no new competitor
  if tg_op = 'UPDATE' and new.value = old.value
     and (old.valid_to is null or (new.valid_to is not null and new.valid_to <= old.valid_to)) then
    return new;
  end if;
  v_other := public.rate_component_conflict(new.country, new.key, (new.value ->> 'percent')::numeric,
                                            new.value -> 'components', new.valid_from, new.valid_to);
  if v_other is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'rate_component_conflict', 'key', v_other),
      'another split of the same rate is in force');
  end if;
  return new;
end;
$function$
