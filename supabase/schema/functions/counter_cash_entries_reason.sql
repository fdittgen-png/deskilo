-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_entries_reason()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.counter_cash_reason_active(new.workspace_id, new.reason, new.kind) then
    perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
  end if;
  return new;
end;
$function$
