-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_standing(p_ob purchase_obligations)
 RETURNS TABLE(left_cents bigint, settled_on date)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv jsonb := public.purchase_obligation_invoice(p_ob);
begin
  if v_inv is null then
    select p_ob.amount_cents - coalesce(sum(a.amount_cents), 0) into left_cents
      from public.purchase_settlement_allocations a
     where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id;
  else
    left_cents := 0;
  end if;
  if left_cents = 0 then
    -- the day of each part is the one its bill shows
    select greatest(max(coalesce(p.reported_paid_on, (coalesce(a.happened_at, a.created_datetime) at time zone 'UTC')::date)),
                    ((v_inv ->> 'issued_at')::timestamptz at time zone public.workspace_zone(p_ob.workspace_id))::date)
      into settled_on
      from public.purchase_settlement_allocations a
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id and a.amount_cents > 0
       and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id);
  end if;
  return next;
end;
$function$
