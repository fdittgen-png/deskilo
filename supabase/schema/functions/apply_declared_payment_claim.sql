-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_declared_payment_claim()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
begin
  if new.kind <> 'credit' or new.category <> 'payment' then return new; end if;
  select * into v_event from public.events where id = new.event_id;
  -- Only the credit of an APPROVED declared payment that names invoices,
  -- and only the first credit naming it: a second row for the same event
  -- (a replay) applies nothing. No client writes ledger rows (the table
  -- has a select policy only): its writers are the server's own functions.
  if v_event.id is null or v_event.type <> 'payment' or v_event.status <> 'confirmed'
     or jsonb_typeof(v_event.payload -> 'claim') is distinct from 'array'
     or exists (select 1 from public.ledger_entries l
                 where l.event_id = new.event_id and l.id <> new.id) then
    return new;
  end if;
  -- What it applied and left out is kept on the payment's event (its
  -- status is untouched, so no decision trigger runs again).
  update public.events
     set payload = payload || jsonb_build_object('claim_outcome', public.apply_payment_claim(new.id,
           array(select (c ->> 'invoice_id')::uuid from jsonb_array_elements(v_event.payload -> 'claim') c),
           new.member_id, v_event.id, v_event.payload ->> 'currency'))
   where id = v_event.id;
  return new;
end;
$function$
