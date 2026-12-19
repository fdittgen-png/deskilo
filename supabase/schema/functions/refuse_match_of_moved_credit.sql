-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refuse_match_of_moved_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform 1 from public.ledger_entries
   where id in (new.payment_ledger_id, new.credit_ledger_id)
   order by id for update;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id in (new.payment_ledger_id, new.credit_ledger_id)
                 or m.reversal_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this credit was moved: it cannot pay an invoice' using errcode = '22023';
  end if;
  if exists (select 1 from public.counter_payment_reversals r
              where r.payment_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this payment was reversed: it cannot pay an invoice' using errcode = 'DKL23', detail = 'reversed';
  end if;
  -- #5136 L3: a bank payment taken back is no customer's money any more.
  if exists (select 1 from public.bank_line_payment_reversals r
              where r.payment_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)
                 or r.reversal_ledger_id in (new.payment_ledger_id, new.credit_ledger_id)) then
    raise exception 'this payment was taken back from its bank movement: it cannot pay an invoice' using errcode = 'DKB01';
  end if;
  return new;
end;
$function$
