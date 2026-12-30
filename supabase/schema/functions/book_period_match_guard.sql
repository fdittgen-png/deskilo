-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_period_match_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_at timestamptz;
begin
  if tg_op = 'DELETE' then
    if old.status = 'confirmed' and pg_trigger_depth() = 1
       and public.book_period_closed(old.workspace_id,
             public.book_local_day(old.workspace_id, coalesce(old.writeoff_at, old.matched_at))) then
      raise exception 'this payment is dated inside a closed period of the books: it cannot be undone';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'confirmed' and new.matched_at = old.matched_at
     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, new.matched_at)) then
    new.matched_at := public.business_now(new.workspace_id);
  end if;
  v_at := coalesce(new.writeoff_at, new.matched_at);
  if (tg_op = 'INSERT' or new.matched_at is distinct from old.matched_at
      or new.writeoff_at is distinct from old.writeoff_at or new.paid_cents is distinct from old.paid_cents)
     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, v_at))
     and not (tg_op = 'UPDATE' and new.writeoff_at is null and old.writeoff_at is null and new.paid_cents < old.paid_cents
              and not public.book_period_closed(old.workspace_id, public.book_local_day(old.workspace_id, old.matched_at))
              and exists (select 1 from public.invoice_match_payments p
                           where p.invoice_id = new.invoice_id and p.payment_ledger_id = new.payment_ledger_id
                             and p.booked_at is not null and p.matched_at = new.matched_at)) then
    raise exception 'this payment is dated inside a closed period of the books: it is booked in the open period';
  end if;
  return new;
end;
$function$
