-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_move_of_taken_back_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.bank_line_payment_reversals b
              where b.payment_ledger_id = new.from_credit_id or b.reversal_ledger_id = new.from_credit_id) then
    raise exception 'this payment was taken back from its bank movement' using errcode = 'DKB01';
  end if;
  return new;
end;
$function$
