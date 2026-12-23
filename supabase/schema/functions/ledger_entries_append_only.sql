-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ledger_entries_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o jsonb;
  n jsonb;
begin
  if tg_op = 'UPDATE' then
    -- The six technical columns (#992) are bookkeeping ABOUT the row,
    -- not the money in it, so a touch trigger may move them.
    o := to_jsonb(old) - public.system_column_names();
    n := to_jsonb(new) - public.system_column_names();
    if o = n then return new; end if;
    raise exception 'a ledger entry is never edited: post a new one';
  end if;

  -- DELETE.
  if coalesce(current_setting('deskilo.ledger_reset', true), '') = tg_relid::text then
    return old;
  end if;
  -- What a match kept as a credit goes when that match is rejected. The request is then waiting (it expires) or just
  -- rejected; that of an approved match is confirmed for good, so its credit is never deleted.
  if old.kind = 'credit' and old.category = 'adjustment' and exists (
       select 1 from public.invoice_match_payments p join public.events e on e.id = p.event_id
        where p.credit_ledger_id = old.id and e.type = 'invoice_payment' and e.status in ('pending', 'rejected')) then
    return old;
  end if;
  if old.kind = 'credit' and old.category = 'payment' and (
       exists (select 1 from public.invoice_matches m
                where m.credit_ledger_id = old.id)
    or exists (select 1 from public.invoice_match_payments p
                where p.credit_ledger_id = old.id)) then
    return old;
  end if;
  raise exception
    'a ledger entry is never deleted: only a payment credit still awaiting '
    'validation may be released';
end;
$function$
