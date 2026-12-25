-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_second_person_right(p_action text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  case p_action
    when 'refund' then return 'recordOutgoingPayments';
    when 'cash_difference' then return 'viewFinances';
    else perform public.refuse('DKL02', '{"reason": "second_person_shape"}'::jsonb, 'a second person approves a refund or a cash difference');
  end case;
  return null;
end;
$function$
