-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposits_on_capture()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_i record;
  v_left bigint := new.amount_cents;
  v_share bigint;
begin
  -- the payment is shared over the invoices it claimed in the order a claim applies them (apply_payment_claim), each
  -- taking at most what it still owes: a lapsed deposit's late money is its own share, never the whole payment
  for v_i in select i.id, x.lapsed,
                    -- a lapsed deposit is credited in full and owes nothing any more: its late money is still what was
                    -- asked for it, less what was paid
                    case when x.lapsed
                         then i.total_cents - case when i.settled_by_invoice_id is not null then (select a.cents from public.invoice_paid_answer(i.id) a)
                                   else coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0) end
                         else public.invoice_still_due_cents(i.id) end as due
               from public.invoices i
               cross join lateral (select exists (select 1 from public.session_deposits d
                                                   where d.invoice_id = i.id and d.state = 'lapsed') as lapsed) x
              where i.id = any (new.claimed_invoice_ids) order by i.issued_at nulls last, i.number, i.id
  loop
    v_share := greatest(least(coalesce(v_i.due, 0), v_left), 0);
    v_left := v_left - v_share;
    if v_i.lapsed then
      perform public.session_deposit_late((select d.id from public.session_deposits d where d.invoice_id = v_i.id for update),
                                          'payment', new.id, v_share, new.ledger_entry_id);
    end if;
  end loop;
  return null;
end;
$function$
