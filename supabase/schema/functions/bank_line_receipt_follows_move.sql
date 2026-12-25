-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_receipt_follows_move()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.bank_line_receipts set payment_ledger_id = new.to_credit_id, member_id = new.to_member_id
   where workspace_id = new.workspace_id and payment_ledger_id = new.from_credit_id;
  return new;
end;
$function$
