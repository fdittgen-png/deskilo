-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_heard_with_records()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'payment_adjustments' then
    update public.payment_intents set reversed_at = reversed_at where id = new.intent_id;
  else
    update public.payment_intents i set reversed_at = i.reversed_at from public.payment_adjustments a where a.id = new.adjustment_id and i.id = a.intent_id;
  end if;
  return null;
end;
$function$
