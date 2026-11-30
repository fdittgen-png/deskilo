-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.guard_payment_allocation_sum()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_amount bigint; v_others bigint;
begin
  if new.payment_ledger_id is null then return new; end if;
  select amount_cents into v_amount from public.ledger_entries
   where id = new.payment_ledger_id for update;
  if v_amount is null then
    raise exception 'unknown payment' using errcode = '22023';
  end if;
  select coalesce(sum(amount_cents), 0) into v_others
    from public.invoice_match_payments
   where payment_ledger_id = new.payment_ledger_id
     and id is distinct from new.id;
  if v_others + new.amount_cents > v_amount then
    raise exception 'the parts of a payment add up to more than the payment'
      using errcode = '22023';
  end if;
  return new;
end;
$function$
