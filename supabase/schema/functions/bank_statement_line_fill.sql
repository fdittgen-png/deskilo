-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statement_line_fill()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.movement_hash is null then
    new.movement_hash := public.bank_movement_hash(new.booking_date, new.value_date, new.amount_cents, new.currency,
      new.reference, new.end_to_end_id, new.counterparty_iban, new.remittance);
  end if;
  if new.bank_account_id is null then
    select s.bank_account_id into new.bank_account_id from public.bank_statements s where s.id = new.statement_id;
  end if;
  return new;
end;
$function$
