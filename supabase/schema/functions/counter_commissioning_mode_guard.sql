-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_commissioning_mode_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.key = 'counter.commissioning_mode' and new.value = '"enforce"'::jsonb
     and (tg_op = 'INSERT' or new.value is distinct from old.value)
     and current_setting('deskilo.counter_commissioning_switch', true) is distinct from 'on' then
    perform public.refuse('DKL01', '{"reason": "enforce_by_command"}'::jsonb, 'the owner switches the commissioning on with its own command');
  end if;
  return new;
end;
$function$
