-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_intents_ledger_matches()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  l public.ledger_entries;
begin
  if new.ledger_entry_id is null then
    return new;
  end if;
  select * into l from public.ledger_entries where id = new.ledger_entry_id;
  if l.id is null
     or l.workspace_id <> new.workspace_id
     or l.member_id <> new.member_id
     or l.kind <> 'credit' or l.category <> 'payment'
     or l.amount_cents <> new.amount_cents then
    raise exception 'a payment intent is associated only with its own payment credit (same workspace, member and amount)';
  end if;
  return new;
end $function$
