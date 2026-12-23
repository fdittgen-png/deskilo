-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' or new.paid_at is distinct from old.paid_at or new.amount_cents <> old.amount_cents
     or (new.status = 'confirmed' and old.status <> 'confirmed') then
    perform public.credit_note_refund_day_check(new.invoice_id, public.book_local_day(new.workspace_id, new.paid_at));
  end if;
  return new;
end
$function$
