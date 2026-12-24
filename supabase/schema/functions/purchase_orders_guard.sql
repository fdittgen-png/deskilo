-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_orders_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.workspace_id is distinct from old.workspace_id
     or new.year is distinct from old.year or new.number is distinct from old.number then
    raise exception 'a purchase order keeps its space and its number';
  end if;
  -- a closed rest is final: no delivery, no cancelling and no edit after it
  if old.closed_at is not null then
    raise exception 'the rest of this purchase order is closed' using errcode = 'DKG32', detail = '{"reason": "closed"}';
  end if;
  if old.state in ('received', 'cancelled') then
    raise exception 'a % purchase order is final', old.state;
  end if;
  if new.state is distinct from old.state and not (
       (old.state = 'draft' and new.state in ('sent', 'cancelled'))
    or (old.state = 'sent' and new.state in ('partly_received', 'received', 'cancelled'))
    or (old.state = 'partly_received' and new.state in ('received', 'cancelled'))) then
    raise exception 'a purchase order does not go from % to %', old.state, new.state;
  end if;
  if old.state <> 'draft' and (
       new.supplier_id is distinct from old.supplier_id or new.currency is distinct from old.currency
    or new.expected_on is distinct from old.expected_on or new.note is distinct from old.note) then
    raise exception 'only a draft purchase order is edited';
  end if;
  return new;
end;
$function$
