-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_counts_reason_code()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.reason_code is not distinct from (case when tg_op = 'UPDATE' then old.reason_code end) then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.reason_code is not null then
    raise exception 'a count''s reason is set once' using errcode = 'DKG08';
  end if;
  if new.reason_code is not null
     and not public.counter_cash_reason_active(new.workspace_id, new.reason_code, 'stock_count_difference') then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
  end if;
  return new;
end;
$function$
