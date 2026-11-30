-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligations_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if new.workspace_id is distinct from old.workspace_id
     or new.purchase_id is distinct from old.purchase_id
     or new.creditor_kind is distinct from old.creditor_kind
     or new.creditor_member_id is distinct from old.creditor_member_id
     or new.creditor_supplier_id is distinct from old.creditor_supplier_id
     or new.amount_cents is distinct from old.amount_cents
     or new.currency is distinct from old.currency then
    raise exception 'a purchase obligation keeps its purchase, creditor and amount';
  end if;
  if old.legacy_member_credit_id is not null
     and new.legacy_member_credit_id is distinct from old.legacy_member_credit_id then
    raise exception 'a purchase obligation keeps the credit it indexes';
  end if;
  return new;
end;
$function$
