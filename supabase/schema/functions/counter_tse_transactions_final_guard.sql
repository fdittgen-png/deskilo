-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_transactions_final_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.state in ('signed', 'failed', 'cancelled') then
    perform public.refuse('DKL03', jsonb_build_object('reason', 'tse_final', 'state', old.state),
      'a signed, failed or cancelled TSE transaction is kept as it is');
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$function$
